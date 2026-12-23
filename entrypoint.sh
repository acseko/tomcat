#!/usr/bin/bash
set -euo pipefail

echo "Tomcat version information"
catalina.sh version

# Optional TLS-only mode: setting TLS_KEYSTORE_FILE (a PKCS12 keystore, mounted read-only into the container)
# starts Tomcat with conf/server-tls.xml: a TLS 1.3 connector on 8443 and no plain HTTP. With OpenJDK 25.0.5+
# the JVM offers the hybrid post-quantum key exchange X25519MLKEM768 first; clients without it fall back to
# classical groups inside TLS 1.3.
if [ -n "${TLS_KEYSTORE_FILE:-}" ]; then
    [ -r "${TLS_KEYSTORE_FILE}" ] || { echo "ERROR: TLS_KEYSTORE_FILE '${TLS_KEYSTORE_FILE}' is not a readable file" >&2; exit 1; }
    [ -n "${TLS_KEYSTORE_PASSWORD:-}" ] || { echo "ERROR: TLS_KEYSTORE_PASSWORD must be set together with TLS_KEYSTORE_FILE" >&2; exit 1; }
    echo "Starting Tomcat with TLS 1.3 on port 8443 (plain HTTP disabled)"
    exec catalina.sh run -config "${CATALINA_HOME}/conf/server-tls.xml"
fi

echo "Starting Tomcat (plain HTTP on port 8080; set TLS_KEYSTORE_FILE to serve post-quantum capable TLS instead)"
# 'run' keeps Tomcat in the foreground and logs to stdout/stderr (so `docker logs` / `podman logs` work, and
# there are no unbounded log files to fill the disk); 'exec' makes it PID 1 so SIGTERM/SIGINT reach the JVM
# and trigger a graceful shutdown.
exec catalina.sh run
