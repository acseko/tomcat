[![Docker Image CI](https://github.com/acseko/tomcat/actions/workflows/docker-image.yml/badge.svg)](https://github.com/acseko/tomcat/actions/workflows/docker-image.yml)

Demo image: Apache Tomcat (10 or 11) with Log4j 2 on UBI 10 and OpenJDK (21 or 25). Nothing for production.

    podman run --rm -it <image>:<tag>

- Tomcat runs in the foreground as PID 1, logs to stdout/stderr (`podman logs` works) and shuts down gracefully on SIGTERM. `--init` is optional (only needed for zombie reaping).
- The container runs as the non-root user `tomcat` (uid/gid 10001). Mounted volumes must be writable by that uid wherever Tomcat writes (`logs`, `temp`, `work`).
- Hardening: shutdown port disabled, error pages do not disclose the Tomcat version, default webapps (manager, examples, ...) removed. Deploy your apps to `/home/tomcat/apache-tomcat/webapps`.
- Tomcat and Log4j are resolved with Maven version ranges at build time; the resolved versions are listed in each CI run's summary, and the image is published with an SBOM and provenance attestation.

https://scout.docker.com/reports/org/acseko/host/hub.docker.com/repo/acseko%2Ftomcat10-java21/tag/latest/digest/sha256%3A54d76c6074e8ea6c3315a2e8b9c5c56608a4df7ced2f2e275ae6dbffcfc3d208?utm_source=hub&utm_medium=actions-button
