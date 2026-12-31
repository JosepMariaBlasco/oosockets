import java.net.*; import java.nio.*; import java.nio.channels.*;
public class Send { public static void main(String[] a) throws Exception {
    try (SocketChannel c = SocketChannel.open(UnixDomainSocketAddress.of(a[0]))) { c.write(ByteBuffer.wrap(a[1].getBytes("UTF-8"))); } } }
