import java.util.function.IntSupplier;

/**
 * Calls a callback as often as it can for a given time, on its own thread:
 * with a RexxProxy as the callback (BsfCreateRexxProxy(obj, , "java.util.function.IntSupplier")),
 * each call is a call from a Java thread into ooRexx through BSF4ooRexx850, i.e. through
 * ooRexx's API (the thread attaches to the Rexx instance and competes for the kernel lock).
 * Counts the calls and the longest time between two calls (ms).
 */
public class CallLoop implements Runnable {
    private final IntSupplier callback;
    private final long millis;
    private volatile long calls = 0;
    private volatile long longestGap = 0;

    public CallLoop(IntSupplier callback, long millis) {
        this.callback = callback;
        this.millis = millis;
    }

    public void run() {
        long end = System.currentTimeMillis() + millis;
        long t = System.nanoTime();
        while (System.currentTimeMillis() < end) {
            callback.getAsInt();
            calls++;
            long n = System.nanoTime();
            longestGap = Math.max(longestGap, (n - t) / 1000000);
            t = n;
        }
    }

    public long getCalls()      { return calls; }
    public long getLongestGap() { return longestGap; }
}
