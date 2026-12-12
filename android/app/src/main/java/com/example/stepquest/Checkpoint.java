package com.example.stepquest;

/** A cumulative counter and monotonic event time from one Android boot. */
public final class Checkpoint {
    public final int boot;
    public final long time, count;

    public Checkpoint(int boot, long time, long count) {
        this.boot = boot;
        this.time = time;
        this.count = count;
    }

    /** Negative means ignore this sample without advancing the checkpoint. */
    public long deltaSince(Checkpoint previous) {
        if (boot < 0 || time < 0 || count < 0) return -1;
        if (previous == null) return 0;
        if (boot < previous.boot || (boot == previous.boot && time <= previous.time)) return -1;
        if (boot != previous.boot || count < previous.count) return 0;
        return count - previous.count;
    }

    /** Isolated emulator fixture, including a late sample from before the reset. */
    public static long sensorReplay() {
        long[] counts = {100, 150, 150, 4, 14, 149};
        long[] times = {1, 2, 3, 4, 5, 2};
        long total = 0;
        Checkpoint previous = null;
        for (int i = 0; i < counts.length; i++) {
            Checkpoint sample = new Checkpoint(1, times[i], counts[i]);
            long delta = sample.deltaSince(previous);
            if (delta >= 0) {
                total += delta;
                previous = sample;
            }
        }
        return total;
    }
}
