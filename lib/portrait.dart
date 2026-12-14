import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class Portrait extends StatefulWidget {
  final String uid;
  final Widget fallback;
  const Portrait({super.key, required this.uid, required this.fallback});
  @override
  State<Portrait> createState() => _PortraitState();
}

class _PortraitState extends State<Portrait> {
  static const limit = 2 * 1024 * 1024;
  Reference get file =>
      FirebaseStorage.instance.ref('users/${widget.uid}/avatar');
  Uint8List? photo, pending;
  double? progress;
  bool busy = false, retryDownload = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      error = null;
      retryDownload = false;
    });
    try {
      final bytes = await file
          .getData(limit)
          .timeout(const Duration(seconds: 15));
      if (mounted) setState(() => photo = bytes);
    } catch (e) {
      if (mounted &&
          !(e is FirebaseException && e.code == 'object-not-found')) {
        setState(() {
          retryDownload = true;
          error = 'Could not load the saved portrait.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> upload({bool retry = false}) async {
    setState(() {
      busy = true;
      error = null;
      retryDownload = false;
    });
    StreamSubscription<TaskSnapshot>? listener;
    try {
      if (!retry) {
        pending = null;
        final picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 512,
          maxHeight: 512,
          requestFullMetadata: false,
        );
        if (picked == null || !mounted) return;
        if (await picked.length() > limit) throw const FormatException();
        // Re-encode the decoded pixels so location and camera metadata stay local.
        final codec = await ui.instantiateImageCodec(
          await picked.readAsBytes(),
          targetWidth: 512,
          allowUpscaling: false,
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            if (frame.image.height > 1024) throw const FormatException();
            final data = await frame.image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            if (data == null || data.lengthInBytes > limit) {
              throw const FormatException();
            }
            pending = data.buffer.asUint8List();
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      }
      if (!mounted) return;
      final task = file.putData(
        pending!,
        SettableMetadata(
          contentType: 'image/png',
          cacheControl: 'private, no-store',
        ),
      );
      listener = task.snapshotEvents.listen((s) {
        if (mounted && s.totalBytes > 0) {
          setState(() => progress = s.bytesTransferred / s.totalBytes);
        }
      }, onError: (Object _) {});
      await task;
      if (mounted) {
        setState(() {
          photo = pending;
          pending = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = pending == null
              ? 'Choose a smaller, readable image up to 2 MiB.'
              : 'Upload failed. Reconnect and retry.',
        );
      }
    } finally {
      await listener?.cancel();
      if (mounted) {
        setState(() {
          busy = false;
          progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      photo == null
          ? widget.fallback
          : ClipOval(
              child: Image.memory(
                photo!,
                width: 88,
                height: 88,
                fit: BoxFit.cover,
                cacheWidth: 256,
                errorBuilder: (_, _, _) => widget.fallback,
              ),
            ),
      if (busy) LinearProgressIndicator(value: progress),
      if (error != null) Text(error!),
      if (!busy && retryDownload)
        TextButton(onPressed: load, child: const Text('Retry download')),
      if (!busy && pending != null)
        TextButton(
          onPressed: () => upload(retry: true),
          child: const Text('Retry upload'),
        ),
      TextButton.icon(
        onPressed: busy ? null : () => upload(),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Upload private portrait'),
      ),
    ],
  );
}
