import java.util.Arrays;
import java.util.function.IntSupplier;

/**
 * Calls a callback again and again on its own thread for a given time, with a pause
 * between the calls, and keeps how long each call took. With a RexxProxy as the callback,
 * each call is a call from Java into ooRexx through BSF4ooRexx850.
 */
public class CallTimes implements Runnable {
    private final IntSupplier callback;
    private final long millis, pause;
    private final long[] times = new long[2000000];      // microseconds
    private volatile int count = 0;

    public CallTimes(IntSupplier callback, long millis, long pause) {
        this.callback = callback; this.millis = millis; this.pause = pause;
    }

    public void run() {
        long end = System.nanoTime() + millis * 1000000;
        try {
            while (System.nanoTime() < end && count < times.length) {
                long t = System.nanoTime();
                callback.getAsInt();
                times[count++] = (System.nanoTime() - t) / 1000;
                if (pause > 0) Thread.sleep(pause);
            }
        } catch (InterruptedException e) { }
    }

    public int getCount() { return count; }

    /** the first call, then of the others: the median, the 99th of 100, the longest (microseconds) */
    public String getSummary() {
        if (count < 2) return count + " " + (count == 0 ? -1 : times[0]) + " -1 -1 -1";
        long[] t = Arrays.copyOfRange(times, 1, count);
        Arrays.sort(t);
        return count + " " + times[0] + " " + t[t.length / 2] + " " + t[(int) (t.length * 0.99)] + " " + t[t.length - 1];
    }
}
