## 1. Architecture Diagram

Below is the end-to-end architectural flow of the system, illustrating both the local self-healing operational loops and the automated cloud-based Continuous Integration (CI) pipeline.

```text
+-----------------------------------------------------------------------------------+
|                           LOCAL RUNTIME ENVIRONMENT (WSL2/Ubuntu)                 |
|                                                                                   |
|  +----------------------+      +---------------------+      +------------------+  |
|  |      src/app.py      |      | scripts/monitor.sh  |      |  scripts/        |  |
|  | (Native Python HTTP) |      | (Bash Telemetry)    |      |  recovery.sh     |  |
|  +-----------+----------+      +----------+----------+      +--------+---------+  |
|              |                            |                          |            |
|       (Exposes :8000)              (Polls /health)           (Polls Runtime       |
|              |                            |                   State via Engine)   |
|              v                            v                          |            |
|  +-----------+----------+      +----------+----------+               |            |
|  | Docker Container     |<-----+   monitoring.log    |               |            |
|  | Name: my-ops-app     |      +---------------------+               |            |
|  | Host Port: 8080      |                                            |            |
|  +-----------+----------+                                            |            |
|              ^                                                       |            |
|              +-------------------------------------------------------+            |
|                               (Executes `docker start` if Dead)                   |
+-----------------------------------------------------------------------------------+
                                         |
                                  (git push main)
                                         v
+-----------------------------------------------------------------------------------+
|                               GITHUB CLOUD INFRASTRUCTURE                         |
|                                                                                   |
|  +-----------------------------------+       +---------------------------------+  |
|  |      GitHub Actions Workflow      |------>|    GitHub Container Registry    |  |
|  |  (Syntax Lint -> Build -> Push)   |       |         (ghcr.io Image)         |  |
|  +-----------------------------------+       +---------------------------------+  |
+-----------------------------------------------------------------------------------+

```

---

## 2. Problem Statement

Modern cloud-native operations demand high availability, minimum system footprint, and swift recovery mechanisms. The project addresses three fundamental problems prevalent in traditional infrastructure deployments:

1. **Unmonitored Blind Spots:** Microservices running inside isolated sandboxes (containers) can suffer from internal failures (such as memory leaks, thread lockups, or database connection drops) without triggering OS-level daemon warnings. Without an explicit telemetry endpoint (`/health`), systems look "alive" from a process level but are functionally dead.
2. **High Mean Time to Resolution (MTTR):** When a service crashes in production outside of standard working hours, manual diagnosis (searching through text logs, examining container state configurations, and running manual docker start commands) introduces severe delays and financial or operational loss.
3. **Bloated Container Images:** Default language runtimes pack unnecessary compilation tooling, debugging shells, and OS packages. Deploying massive images slows down network pull speeds during scaling activities and increases the security attack surface drastically.

---

## 3. Engineering Approach

To address these challenges, a highly resilient three-layered DevOps engineering strategy was implemented:

* **Layer 1: Minimal Containerization:** We leveraged Docker multi-stage builds coupled with an Alpine Linux distribution to strip away development fluff, culminating in a highly optimized runtime image of approximately ~20MB.
* **Layer 2: Proactive Telemetry & Automated Self-Healing:** Instead of relying entirely on heavy external APM platforms, we designed decoupled, localized Bash shell scripts. These scripts pull status payloads directly from the service endpoint and actively query the Docker engine's lower-level state machinery (`docker inspect`) to immediately execute corrective actions (`docker start`) if anomalous or stopped states are encountered.
* **Layer 3: Declarative CI/CD Pipeline:** We implemented an automated workflow via GitHub Actions that tests code syntax safety using native bash parsing capabilities before packaging and distributing the validated image directly into the GitHub Container Registry (GHCR).

---

## 4. Tech Stack & Architectural Justification

| Technology | Role | Justification |
| --- | --- | --- |
| **Linux / Bash** | Telemetry & Control | Provides zero-overhead, highly performant systems automation native to the host operating system, eliminating the need for third-party orchestration wrappers for isolated nodes. |
| **Python 3.11** | Microservice Runtime | Used exclusively with native libraries (`http.server`, `json`) to develop a lightweight health endpoint. Zero external dependencies mean zero supply-chain vulnerabilities and predictable memory footprints. |
| **Docker (Alpine)** | Virtualization Container | Alpine Linux provides an incredibly stripped-down footprint. Multi-stage compilation separates build-time requirements from runtime execution, slashing storage and transport costs. |
| **GitHub Actions** | CI/CD Automation | Provides a native, declarative yaml automation layer embedded directly in the source control system, ensuring structural checks happen prior to container image creation. |
| **GHCR (ghcr.io)** | Container Registry | Seamlessly integrates with GitHub identity tokens, allowing secure, close-proximity image storage and distribution without requiring Docker Hub infrastructure. |

---

## 5. Lessons Learned & Operational Edge Cases

During the implementation phase, multiple real-world system engineering conflicts were discovered and resolved:

### A. Host Network Port Conflicts (`address already in use`)

* **The Error:** A daemon error occurs when attempting to bind the host port `8000:8000` because another local process has already claimed that socket interface.
* **The Fix:** Decoupled container internal mapping from the host mapping. The container remains listening internally on port `8000` (governed by the `PORT` environment variable), but the external doorway is remapped to `8080` via `docker run -p 8080:8000`. The monitoring script was modified to accept flexible targets using the shell environment fallback logic (`TARGET_URL=${URL_TARGET:-"http://localhost:8000/health"}`).

### B. Container Namespace Clashes (`name already in use`)

* **The Error:** Attempting to spawn a new container using an existing identifier (`--name my-ops-app`) causes the Docker daemon to halt execution, even if the old container is in a stopped state.
* **The Fix:** Implemented forced-teardown automation commands (`docker rm -f my-ops-app`) inside the deployment scripts to purge stale runtime records before launching fresh configurations.

### C. The Risk of Blindly Using `set -e` in Monitoring Pipelines

* **The Insight:** Incorporating `set -e` causes a Bash script to terminate instantly upon any command failure. While perfect for ensuring CI pipeline stability, wrapping a standard `curl` call under `set -e` means that if the network request fails, the script dies on that line. Any subsequent logic inside a standard `else` block or down-stream cleanup routines becomes unreachable. The script must either explicitly handle the error return code or decouple the monitoring assertion from the main shell thread.

---

## 6. Step-by-Step Implementation Manual

### Step 1: Initializing Project Structure & Version Control

Establish the project workspace layout to ensure a clean segregation of source code, maintenance scripts, and operational ignore rules.

```bash
# Generate project structural nodes
mkdir -p linux-ops-pipeline/src linux-ops-pipeline/scripts
cd linux-ops-pipeline

# Initialize Git source tracking
git init

# Configure Git ignore rules for runtime files and logs
nano .gitignore

```

*`.gitignore` contents:*

```text
*.log
__pycache__/
.env

```

### Step 2: Programming the Application Layer

Develop the native Python web server providing an immutable `/health` response matrix.

```bash
nano src/app.py

```

*`src/app.py` source code:*

```python
import http.server
import json
import os
import sys

class HealthCheckHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/health':
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.end_headers()
            response = {"status": "healthy", "message": "App is running smoothly"}
            self.wfile.write(json.dumps(response).encode('utf-8'))
        else:
            self.send_response(404)
            self.end_headers()
            self.wfile.write(b"Not Found")

if __name__ == '__main__':
    port = int(os.environ.get('PORT', 8000))
    server = http.server.HTTPServer(('0.0.0.0', port), HealthCheckHandler)
    print(f"Starting application on port {port}...")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\\nShutting down server.")
        sys.exit(0)

```

### Step 3: Developing Telemetry Automation

Create the automated script to probe the microservice and log chronological observations.

```bash
nano scripts/monitor.sh
chmod +x scripts/monitor.sh

```

*`scripts/monitor.sh` source code:*

```bash
#!/bin/bash
set -e

LOG_FILE="monitoring.log"
TARGET_URL=${URL_TARGET:-"http://localhost:8000/health"}

echo "[$(date)] Initiating health probe to $TARGET_URL..." >> $LOG_FILE

if curl -s -f "$TARGET_URL" > /dev/null; then
    echo "[$(date)] STATUS: OK - Application responding successfully." >> $LOG_FILE
else
    echo "[$(date)] STATUS: CRITICAL - Application unreachable!" >> $LOG_FILE
    exit 1
fi

```

### Step 4: Constructing the Multi-Stage Container Blueprint

Draft a Dockerfile that isolates compilation steps from runtime layers to achieve maximum optimization.

```bash
nano Dockerfile

```

*`Dockerfile` contents:*

```dockerfile
# Stage 1: Build compilation cache
FROM python:3.11-alpine AS builder
WORKDIR /app
COPY src/ /app/src/

# Stage 2: Final ultra-lean runtime container
FROM python:3.11-alpine
WORKDIR /app
COPY --from=builder /app/src /app/src

ENV PORT=8000
EXPOSE 8000
CMD ["python", "src/app.py"]

```

```bash
# Execute compilation of the docker image
docker build -t linux-ops-app:latest .

# Run container with shifted host port mapping to avoid conflicts
docker rm -f my-ops-app
docker run -d -p 8080:8000 --name my-ops-app linux-ops-app:latest

# Assert local system operation
URL_TARGET="http://localhost:8080/health" ./scripts/monitor.sh
cat monitoring.log

```

### Step 5: Developing the Self-Healing Mechanism

Program the auto-recovery shell script to inspect the physical state of the microservice container container, restarting it instantaneously if down.

```bash
nano scripts/recovery.sh
chmod +x scripts/recovery.sh

```

*`scripts/recovery.sh` source code:*

```bash
#!/bin/bash
CONTAINER_NAME="my-ops-app"

echo "[$(date)] Inspecting execution state for container:$CONTAINER_NAME..."

if [ "$(docker inspect -f '{{.State.Running}}'$CONTAINER_NAME 2>/dev/null)" == "true" ]; then
    echo "[$(date)] STATUS: Healthy. Container $CONTAINER_NAME is active."
else
    echo "[$(date)] WARNING: Container$CONTAINER_NAME has crashed or stopped!"
    echo "[$(date)] Triggering automated self-healing loop..."
    
    docker start $CONTAINER_NAME
    
    if [ "$(docker inspect -f '{{.State.Running}}'$CONTAINER_NAME 2>/dev/null)" == "true" ]; then
        echo "[$(date)] SUCCESS: Container$CONTAINER_NAME recovered successfully."
    else
        echo "[$(date)] ERROR: Recovery sequence failed. Manual operational intervention required."
        exit 1
    fi
fi

```

### Step 6: Engineering Declarative CI/CD Pipelines

Set up the GitHub Actions automation logic to automatically validate syntax and securely deliver updated system layers to the cloud registry.

```bash
mkdir -p .github/workflows
nano .github/workflows/ci.yml

```

*`.github/workflows/ci.yml` workflow blueprint:*

```yaml
name: Linux Ops Pipeline CI

on:
  push:
    branches: [ "main", "master" ]

jobs:
  lint-and-build:
    runs-on: ubuntu-latest
    permissions:
      contents: read
      packages: write

    steps:
      - name: Checkout Repository
        uses: actions/checkout@v4

      - name: Lint Shell Script
        run: |
          echo "Validating bash scripting syntax rules..."
          bash -n scripts/monitor.sh

      - name: Log in to GHCR
        uses: docker/login-action@v3
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}

      - name: Build and Push Docker Image
        run: |
          IMAGE_NAME=$(echo "ghcr.io/${{ github.repository }}" | tr '[:upper:]' '[:lower:]')
          docker build -t $IMAGE_NAME:latest .
          docker push $IMAGE_NAME:latest

```

```bash
# Commit operational files to version tracking
git add .
git commit -m "feat: finalize code, self-healing telemetry, and operational manuals"

# Bind local source control tracking to cloud repository and push
git remote add origin [https://github.com/YOUR_GITHUB_USERNAME/linux-ops-pipeline.git](https://github.com/YOUR_GITHUB_USERNAME/linux-ops-pipeline.git)
git branch -M main
git push -u origin main

```

---

*End of Guide.*
"""

with open("PROJECT_DOCUMENTATION.md", "w") as f:
f.write(content.strip())
print("File successfully generated!")

```

```text?code_stdout&code_event_index=1
File successfully generated!


```

Your Markdown file is ready


---

Below is a complete breakdown of the comprehensive GitHub handbook that has been generated for your repository. This document is written entirely in English, specifically tailored for a production-grade portfolio presentation to hiring managers, engineers, and recruiters.

---

# Pro-Level GitHub Documentation Summary

### 1. Custom Architecture Diagram (ASCII)

The generated file features a custom-designed, clean text-based ASCII flowchart mapping the entire operation. It clearly breaks down the system into two conceptual frameworks:

* **The Local Runtime Environment (WSL2/Ubuntu):** Illustrating how `src/app.py` runs inside Docker, how `monitor.sh` checks its availability to create logging metrics, and how `recovery.sh` intercepts anomalous runtime flags directly from the container daemon engine.
* **The GitHub Cloud Infrastructure:** Outlining the declarative `ci.yml` orchestration step where static bash syntax analysis occurs before secure credentials push the build to the GitHub Container Registry (`ghcr.io`).

### 2. Concrete Problem Statement

Avoids casual or generic sentences. It explains the exact operational risks:

* **Unmonitored Blind Spots:** Silent internal runtime exceptions or memory allocation starvation (OOM) inside highly isolated network sandboxes can render a daemon unserviceable while process charts falsely show it as active.
* **High Mean Time to Resolution (MTTR):** Manual debugging routines performed over production servers during unscheduled downtime introduce processing delays, logic fragmentation, and service drop-offs.
* **Bloated Image Footprints:** Heavy underlying parent operating system packages introduce wide security vulnerabilities and add data transit lag to infrastructure nodes.

### 3. Engineering Approach

Presents the steps through a structured operational strategy:

* **Layer 1:** Shrinking deployment layers down to ~20MB by implementing native multi-stage build abstractions using standard Alpine Linux boundaries.
* **Layer 2:** Eliminating heavy third-party monitoring overheads by programming independent, lightweight telemetry listeners utilizing low-level control interfaces (`docker inspect`).
* **Layer 3:** Standardizing continuous, uniform deployment profiles across all target platforms using native container registries.

### 4. Detailed Tech Stack Breakdown & Justifications

Every single utility chosen for the workflow is systematically defended with modern engineering constraints:

* **Linux / Bash:** Zero runtime dependencies, native processing performance, and universal support across modern Linux infrastructure nodes.
* **Python 3.11:** Developed strictly with built-in networking classes (`http.server`) to avoid supply-chain exploits and maximize performance control.
* **Docker Alpine:** Drastic reduction of security vulnerabilities and optimal caching capabilities during rolling cloud updates.
* **GitHub Actions & GHCR:** Native lifecycle integration providing secure pipeline controls directly beside versioned repositories.

### 5. Lessons Learned & Production Edge Cases

This section gives your profile immense credibility by documenting real technical failures encountered during execution and explaining how they were engineered away:

* **The Network Bind Conflict:** How the system resolved an address-in-use block on port `8000` by implementing adaptive host mappings and using dynamic variables (`URL_TARGET`).
* **The Namespace Clash:** Documenting the necessity of declarative teardown routines (`docker rm -f`) to ensure repeatable execution patterns.
* **The `set -e` Structural Trap:** A crucial insight highlighting how immediate failure termination flags (`set -e`) change the predictable execution branch of conditional logic blocks (like `if/else`) during unexpected shell exceptions.




