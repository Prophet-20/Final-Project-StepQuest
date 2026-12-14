import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Authenticated downloads keep player photos out of public download URLs.
class AvatarPhoto extends StatefulWidget {
  const AvatarPhoto({super.key, required this.uid});
  final String uid;
  @override
  State<AvatarPhoto> createState() => _AvatarPhotoState();
}

class _AvatarPhotoState extends State<AvatarPhoto> {
  Uint8List? bytes;
  bool busy = true;
  String message = '';
  Reference get photo =>
      FirebaseStorage.instance.ref('users/${widget.uid}/avatar');

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await photo.getData(2 * 1024 * 1024);
      if (mounted) setState(() => bytes = result);
    } on FirebaseException catch (error) {
      if (error.code != 'object-not-found') {
        message = 'Photo could not be loaded. Check your connection.';
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> upload() async {
    setState(() {
      busy = true;
      message = '';
    });
    try {
      final selected = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 80,
      );
      if (selected == null) return;
      final data = await selected.readAsBytes();
      if (data.length > 2 * 1024 * 1024) {
        throw StateError('Choose a photo smaller than 2 MB.');
      }
      final jpeg = data.length > 2 && data[0] == 0xff && data[1] == 0xd8;
      final png =
          data.length > 8 &&
          data[0] == 0x89 &&
          data[1] == 0x50 &&
          data[2] == 0x4e &&
          data[3] == 0x47;
      if (!jpeg && !png) throw StateError('Choose a JPEG or PNG photo.');
      await photo.putData(
        data,
        SettableMetadata(contentType: jpeg ? 'image/jpeg' : 'image/png'),
      );
      // Fetch the saved bytes, verifying the download path as well as upload.
      final saved = await photo.getData(2 * 1024 * 1024);
      if (mounted) {
        setState(() {
          bytes = saved;
          message = 'Photo saved to your account.';
        });
      }
    } on StateError catch (error) {
      message = error.message;
    } catch (_) {
      message = 'Photo could not be saved. Check your connection and retry.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (bytes != null)
        ClipOval(
          child: Image.memory(
            bytes!,
            width: 96,
            height: 96,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const Icon(Icons.person, size: 72),
          ),
        )
      else
        const Icon(Icons.person_outline, size: 72),
      TextButton.icon(
        onPressed: busy ? null : upload,
        icon: const Icon(Icons.photo_library_outlined),
        label: const Text('Choose profile photo'),
      ),
      if (busy) const LinearProgressIndicator(),
      if (message.isNotEmpty) Text(message),
      const SizedBox(height: 20),
    ],
  );
}
