import com.example.stepquest.Checkpoint;

public class SensorReplay {
    public static void main(String[] args) {
        long total = Checkpoint.sensorReplay();
        if (total != 60) throw new AssertionError("Replay credited " + total);
        long[] times = {1, 2, 3, 4, 5, 2, 6};
        long[] counts = {100, 150, 150, 4, 14, 149, 15};
        long[] expected = {0, 50, 0, 0, 10, -1, 1};
        Checkpoint saved = null;
        for (int i = 0; i < counts.length; i++) {
            Checkpoint sample = new Checkpoint(1, times[i], counts[i]);
            long delta = sample.deltaSince(saved);
            if (delta != expected[i]) throw new AssertionError("Unexpected delta at sample " + i);
            if (delta >= 0) saved = sample;
        }
        Checkpoint before = new Checkpoint(8, 99, 150);
        if (new Checkpoint(9, 1, 300).deltaSince(before) != 0 ||
            new Checkpoint(7, 199, 900).deltaSince(before) != -1 ||
            new Checkpoint(8, 99, 180).deltaSince(before) != -1 ||
            new Checkpoint(8, 100, -5).deltaSince(before) != -1) {
            throw new AssertionError("Boot, ordering or validation failed");
        }
        System.out.println("SensorReplay passed: 60 credited steps. Raw sum including delayed sample: 567.");
    }
}
