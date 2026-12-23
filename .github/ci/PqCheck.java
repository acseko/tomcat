import java.security.cert.X509Certificate;
import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLSocket;
import javax.net.ssl.TrustManager;
import javax.net.ssl.X509TrustManager;

/**
 * CI helper for the post-quantum TLS smoke test: performs one TLS 1.3 handshake and prints the protocol.
 * The negotiated key exchange group is read by the caller from the -Djavax.net.debug=ssl:handshake output.
 *
 * It trusts every certificate, so it must only be used against the throw-away test server on localhost.
 */
public class PqCheck {
    public static void main(String[] args) throws Exception {
        if (args.length != 2) {
            System.err.println("usage: PqCheck <host> <port>");
            System.exit(2);
        }
        TrustManager[] trustAll = { new X509TrustManager() {
            public void checkClientTrusted(X509Certificate[] chain, String authType) { }
            public void checkServerTrusted(X509Certificate[] chain, String authType) { }
            public X509Certificate[] getAcceptedIssuers() { return new X509Certificate[0]; }
        } };
        SSLContext context = SSLContext.getInstance("TLSv1.3");
        context.init(null, trustAll, null);
        try (SSLSocket socket = (SSLSocket) context.getSocketFactory()
                .createSocket(args[0], Integer.parseInt(args[1]))) {
            socket.startHandshake();
            System.out.println("protocol=" + socket.getSession().getProtocol());
        }
    }
}
