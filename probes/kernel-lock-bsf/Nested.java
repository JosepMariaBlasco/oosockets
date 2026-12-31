import java.util.concurrent.atomic.AtomicInteger;
import java.util.function.IntUnaryOperator;

/** Starts short-lived threads; each one calls a callback (a RexxProxy), which can call back(n) here again. */
public class Nested {
    static volatile IntUnaryOperator callback;
    static final AtomicInteger good = new AtomicInteger(), bad = new AtomicInteger();

    /** called by Rexx from within the callback: calls the callback again, one level deeper */
    public static int back(int n) { return callback.applyAsInt(n); }

    public static String run(IntUnaryOperator cb, int threads, int rounds, int depth) throws InterruptedException {
        callback = cb;
        for (int r = 0; r < rounds; r++) {
            Thread[] t = new Thread[threads];
            for (int i = 0; i < threads; i++) {
                (t[i] = new Thread(() -> {
                    try { if (cb.applyAsInt(depth) == depth) good.incrementAndGet(); else bad.incrementAndGet(); }
                    catch (Throwable e) { bad.incrementAndGet(); e.printStackTrace(); }
                })).start();
            }
            for (Thread x : t) x.join();
        }
        return good + " good, " + bad + " bad";
    }
}
