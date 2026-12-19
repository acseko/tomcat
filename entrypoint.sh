#!/usr/bin/bash
set -euo pipefail

echo "Tomcat version information"
catalina.sh version

echo "Starting Tomcat"
# 'run' keeps Tomcat in the foreground and logs to stdout/stderr (so `docker logs` / `podman logs` work, and
# there are no unbounded log files to fill the disk); 'exec' makes it PID 1 so SIGTERM/SIGINT reach the JVM
# and trigger a graceful shutdown.
exec catalina.sh run
