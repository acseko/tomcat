[![Docker Image CI](https://github.com/acseko/tomcat/actions/workflows/docker-image.yml/badge.svg)](https://github.com/acseko/tomcat/actions/workflows/docker-image.yml)

Demo image: Apache Tomcat (10 or 11) with Log4j 2 on UBI 10 and OpenJDK 25. Nothing for production.

    podman run --rm -it <image>:<tag>

- Tomcat runs in the foreground as PID 1, logs to stdout/stderr (`podman logs` works) and shuts down gracefully on SIGTERM. `--init` is optional (only needed for zombie reaping).
- The container runs as the non-root user `tomcat` (uid/gid 10001). Mounted volumes must be writable by that uid wherever Tomcat writes (`logs`, `temp`, `work`).
- Hardening: shutdown port disabled, error pages do not disclose the Tomcat version, default webapps (manager, examples, ...) removed. Deploy your apps to `/home/tomcat/apache-tomcat/webapps`.
- Tomcat and Log4j are resolved with Maven version ranges at build time; the resolved versions are listed in each CI run's summary, and the image is published with an SBOM and provenance attestation.

## Post-quantum TLS (hybrid key exchange)

The image is set up so that TLS connections can use the hybrid key exchange `X25519MLKEM768` (X25519 + ML-KEM-768, FIPS 203). It protects recorded traffic against "harvest now, decrypt later" attacks.

- **OpenJDK 25.0.5 or newer is required** (UBI 10 `java-25-openjdk`). OpenJDK 21 has no hybrid TLS key exchange, so no Java 21 images are built any more and the `Dockerfile` fails the build for an older JDK.
- **Plain HTTP on 8080 stays the default.** To serve TLS 1.3 on 8443 instead (plain HTTP is then disabled), mount a PKCS12 keystore and set the two variables:

      podman run --rm -it -p 8443:8443 -v ./tls:/tls:ro,Z \
        -e TLS_KEYSTORE_FILE=/tls/keystore.p12 -e TLS_KEYSTORE_PASSWORD=<password> <image>:<tag>

  The JVM offers `X25519MLKEM768` first; clients without hybrid support fall back to classical groups within TLS 1.3. Environment variables are visible to anyone who can inspect the container, so do not reuse that password elsewhere.
- **CI checks it.** The workflow starts the built image with a throw-away certificate and fails unless the handshake negotiates `X25519MLKEM768`, so a JDK or crypto-policy change that silently drops the hybrid group is caught before publishing.
- **Limits.** The hybrid key exchange protects confidentiality only: certificates and signatures are still classical, because no public CA issues post-quantum certificates yet. Java does not use the hybrid groups when the host runs in FIPS mode.

https://scout.docker.com/reports/org/acseko/host/hub.docker.com/repo/acseko%2Ftomcat10-java25/tag/latest/digest/sha256%3Af03dba1e30749b911e858d4e24697a8d2fb7776c52b72f08d3ebc8ad5ff9af3f?utm_source=hub&utm_medium=actions-button
