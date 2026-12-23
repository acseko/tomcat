# syntax=docker/dockerfile:1

# TODO: pin the base image by digest (tags are mutable), e.g.
#   docker buildx imagetools inspect redhat/ubi10:latest
#   FROM redhat/ubi10:latest@sha256:<digest>
# Dependabot (docker ecosystem, see .github/dependabot.yml) then keeps the digest current.

############################################################
# Stage 1: unpack and harden Tomcat (nothing from here ends
# up in the final image except /opt/apache-tomcat)
############################################################
FROM redhat/ubi10:latest AS tomcat-builder

WORKDIR /build
COPY target/packages/tomcat-*.tar.gz ./

# Unpack Tomcat without the bundled webapps (manager, examples, docs, ...) and harden conf/server.xml:
#   - disable the shutdown port (stop the container with a signal instead)
#   - hide the Tomcat version / stack traces on error pages
#   - add the health check valve
# The sed edits are guarded: if upstream's server.xml layout changes, the build fails
# instead of silently producing an unhardened image.
RUN set -eu; \
    fail() { echo "ERROR: $*" >&2; exit 1; }; \
    mkdir -p /opt/apache-tomcat; \
    tar -xzf "$(ls tomcat-*.tar.gz | head -1)" -C /opt/apache-tomcat \
        --strip-components=1 --no-same-owner \
        --exclude='apache-tomcat-*/webapps/*'; \
    cd /opt/apache-tomcat; \
    mkdir -p webapps; \
    [ "$(grep -c '<Server port="8005" shutdown="SHUTDOWN">' conf/server.xml)" = 1 ] || fail "unexpected <Server> element in server.xml"; \
    [ "$(grep -c '</Host>' conf/server.xml)" = 1 ] || fail "expected exactly one </Host> in server.xml"; \
    sed -i \
        -e 's|<Server port="8005" shutdown="SHUTDOWN">|<Server port="-1" shutdown="SHUTDOWN">|' \
        -e 's|<Listener className="org.apache.catalina.core.AprLifecycleListener" />|<!-- & -->|' \
        -e 's|^\( *\)</Host>|\1  <Valve className="org.apache.catalina.valves.HealthCheckValve" />\n\1  <Valve className="org.apache.catalina.valves.ErrorReportValve" showReport="false" showServerInfo="false" />\n\1</Host>|' \
        conf/server.xml; \
    grep -q '<Server port="-1"' conf/server.xml || fail "shutdown port was not disabled"; \
    grep -q 'valves.HealthCheckValve' conf/server.xml || fail "HealthCheckValve was not added"; \
    grep -q 'valves.ErrorReportValve' conf/server.xml || fail "ErrorReportValve was not added"; \
    printf '\n%s\n%s\n' \
        "org.apache.tomcat.util.digester.REPLACE_SYSTEM_PROPERTIES=true" \
        "org.apache.tomcat.util.digester.PROPERTY_SOURCE=org.apache.tomcat.util.digester.EnvironmentPropertySource" \
        >> conf/catalina.properties

############################################################
# Stage 2: runtime image
############################################################
FROM redhat/ubi10:latest

ARG OPENJDK_MAJOR_VERSION=25
ARG TOMCAT_MAJOR_VERSION

LABEL org.opencontainers.image.title=MyTomcatDemo
LABEL org.opencontainers.image.description="Nothing to prod, only demo"
LABEL org.opencontainers.image.vendor=acseko
LABEL hu.acseko.tomcat.major-version=${TOMCAT_MAJOR_VERSION}

# Only the JDK is installed: no EPEL, no xmlstarlet/jq/lsof/procps/tini.
# (tini is not needed: Tomcat runs as PID 1 via exec and handles SIGTERM itself; use `--init` if you want zombie reaping.)
# The python site-packages are removed afterwards, so dnf cannot be used inside the final image.
RUN dnf update -y --disableplugin=subscription-manager && \
    dnf install -y --disableplugin=subscription-manager java-${OPENJDK_MAJOR_VERSION}-openjdk-headless && \
    dnf clean all && \
    rm -rf /var/cache/dnf /var/cache/yum && \
    rm -rf /usr/lib/python*/site-packages/* /usr/lib64/python*/site-packages/* && \
    groupadd --system --gid 10001 tomcat && \
    useradd --system --uid 10001 --gid tomcat --no-create-home --home-dir /home/tomcat --shell /sbin/nologin tomcat && \
    ln -s "$(dirname "$(dirname "$(realpath "$(which java)")")")" /usr/lib/jvm/openjdk

# Post-quantum TLS: the hybrid key exchange X25519MLKEM768 (ML-KEM, FIPS 203) is in OpenJDK 25.0.5 and newer;
# OpenJDK 21 does not have it. Fail the build instead of silently shipping an image that can only negotiate
# classical key exchange. (RHEL in FIPS mode disables the hybrid groups in Java.)
RUN set -eu; \
    fail() { echo "ERROR: $*" >&2; exit 1; }; \
    [ "${OPENJDK_MAJOR_VERSION}" -ge 25 ] || fail "post-quantum TLS needs OpenJDK 25 or newer (OPENJDK_MAJOR_VERSION=${OPENJDK_MAJOR_VERSION})"; \
    cur="$(java -XshowSettings:properties -version 2>&1 | sed -n 's/^ *java\.version = //p')"; \
    [ -n "${cur}" ] || fail "could not determine the installed OpenJDK version"; \
    [ "$(printf '%s\n%s\n' 25.0.5 "${cur}" | sort -V | head -n 1)" = "25.0.5" ] || fail "OpenJDK ${cur} is older than 25.0.5 (no hybrid ML-KEM key exchange)"; \
    echo "OpenJDK ${cur}: hybrid post-quantum TLS key exchange available"

ENV JAVA_HOME=/usr/lib/jvm/openjdk
ENV CATALINA_HOME=/home/tomcat/apache-tomcat
ENV PATH=${PATH}:/home/tomcat:${CATALINA_HOME}/bin

COPY --from=tomcat-builder /opt/apache-tomcat ${CATALINA_HOME}
COPY target/packages/log4j*.jar ${CATALINA_HOME}/lib/
COPY --chmod=0555 entrypoint.sh /home/tomcat/entrypoint.sh
# TLS-only server config, used by entrypoint.sh when TLS_KEYSTORE_FILE is set (lands in conf/, so the permission fix below covers it).
COPY server-tls.xml ${CATALINA_HOME}/conf/server-tls.xml

# Program files stay root-owned and read-only for the tomcat user;
# only logs/temp/work and conf/Catalina (runtime state) are writable by it.
RUN set -eu; \
    cd "${CATALINA_HOME}"; \
    chmod 755 bin/*.sh; \
    chmod -R go+rX bin lib; \
    chgrp -R tomcat conf; \
    chmod -R g+rX,o-rwx conf; \
    mkdir -p conf/Catalina/localhost logs temp work; \
    chown -R tomcat:tomcat logs temp work conf/Catalina

WORKDIR ${CATALINA_HOME}
USER 10001:10001

ENTRYPOINT ["/home/tomcat/entrypoint.sh"]
