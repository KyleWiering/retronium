# Bazel Build System - Implementation Summary

## ✅ COMPLETED

The Retronium project now uses Bazel as its primary build system for all components.

---

## 📦 Build Targets

### Server Binaries (Go)

```bash
# Development binary (native architecture - Windows/Mac/Linux)
bazel build //server/wayframe-server:retronium-dev

# Production binary (ARM64 for EC2 Graviton)
bazel build //server/wayframe-server:retronium

# AMD64 binary (for x86 servers)
bazel build //server/wayframe-server:retronium-amd64
```

### Client Assets

```bash
# Tarball of client files (HTML, CSS, JS)
bazel build //:client_tar

# All client source files
bazel build //:client_sources
```

---

## 📁 Project Structure

```
retronium/
├── WORKSPACE                 # Bazel workspace with dependencies
├── BUILD.bazel               # Root BUILD file (client assets)
├── .bazelrc                  # Bazel configuration
├── .bazelversion             # Bazel version (7.1.0)
├── app.js                    # Client JavaScript
├── index.html                # Client HTML
├── styles.css                # Client CSS
├── server/
│   ├── BUILD.bazel           # Server package exports
│   └── wayframe-server/
│       ├── BUILD.bazel       # Go binary definitions
│       ├── main.go           # Server entry point
│       ├── Dockerfile        # Container build (for Docker)
│       ├── api/
│       │   ├── BUILD.bazel   # API library
│       │   └── session.go    # REST API handlers
│       └── ws/
│           ├── BUILD.bazel   # WebSocket library
│           └── hub.go        # WebSocket hub
└── tests/
    └── BUILD.bazel           # Test package
```

---

## 🔧 Dependencies

### Go Libraries (via gazelle)
- `github.com/google/uuid` - UUID generation
- `github.com/gorilla/websocket` - WebSocket support
- `golang.org/x/net` - Network utilities

### Bazel Rules
- `io_bazel_rules_go` v0.48.1 - Go build rules
- `bazel_gazelle` v0.37.0 - Go dependency management
- `rules_pkg` v0.10.1 - Package/archive rules

---

## 🚀 GitHub Actions Workflows

### build-deploy-bazel.yml
Main CI/CD workflow using Bazel:
1. **Build Job**: Compiles server (ARM64/AMD64) and client assets
2. **Container Job**: Builds and pushes Docker images to GHCR
3. **Deploy Job**: Deploys ARM64 binary to EC2 via SSH
4. **Deploy Static Job**: (Optional) Deploys client assets to S3

### test-e2e-bazel.yml
E2E testing workflow:
1. Builds server with Bazel
2. Runs Playwright E2E tests
3. Reports results to PR

---

## 💻 Local Development

### Prerequisites
- Bazel 7.1.0+ (via Bazelisk)
- Go 1.21+ (for manual builds)

### Quick Start

```bash
# Install Bazelisk (Bazel version manager)
# macOS: brew install bazelisk
# Windows: choco install bazelisk
# Linux: npm install -g @bazel/bazelisk

# Build development binary
bazel build //server/wayframe-server:retronium-dev

# Run server
./bazel-bin/server/wayframe-server/retronium-dev_/retronium-dev.exe -port 9000
# or on Linux/Mac:
./bazel-bin/server/wayframe-server/retronium-dev_/retronium-dev -port 9000

# Serve frontend
# Open index.html in browser or use any HTTP server
```

### Build Commands

```bash
# Build everything
bazel build //...

# Build specific target
bazel build //server/wayframe-server:retronium-dev

# Clean build cache
bazel clean

# Full clean (including external dependencies)
bazel clean --expunge

# Query available targets
bazel query //...
```

---

## 🐳 Container Builds

Container images are built using Docker (not Bazel rules_docker) due to cross-platform compatibility.

### Local Docker Build

```bash
cd server/wayframe-server

# Build AMD64 image
docker build -t retronium:latest .

# Build ARM64 image
docker build --build-arg TARGETARCH=arm64 -t retronium:arm64 .
```

### CI Docker Build
GitHub Actions uses `docker/build-push-action` to build and push images to GHCR:
- `ghcr.io/<repo>/server:latest-amd64`
- `ghcr.io/<repo>/server:latest-arm64`

---

## 📋 Configuration Files

### WORKSPACE
Defines external dependencies:
- Rules Go for compiling Go code
- Gazelle for dependency management
- Rules pkg for packaging

### BUILD.bazel (root)
Defines:
- `client_sources` - Filegroup of client files
- `client_tar` - Tarball of client assets

### .bazelrc
Build configuration:
- Optimized builds by default
- Platform configurations (arm64, amd64)
- CI-specific settings
- Test configuration

### .bazelversion
Specifies Bazel version: `7.1.0`

---

## ⚠️ Platform Notes

### Windows
- Container builds (rules_docker) don't work on Windows
- Use `bazel build //server/wayframe-server:retronium-dev` for local development
- Container images are built in CI (Linux)

### Linux/macOS
- Full build support including cross-compilation
- Container image building works with Docker installed

### CI (GitHub Actions)
- Uses Ubuntu runners
- Full Bazel build support
- Docker container builds using standard Docker actions

---

## 🔄 Migration from go build

The project previously used `go build` directly. Now:

| Old Command | New Command |
|-------------|-------------|
| `go build` | `bazel build //server/wayframe-server:retronium-dev` |
| `go test` | `bazel test //...` (when tests added) |
| `GOOS=linux GOARCH=arm64 go build` | `bazel build //server/wayframe-server:retronium` |

### Benefits of Bazel
- ✅ Reproducible builds
- ✅ Hermetic dependency management
- ✅ Cached builds (faster CI)
- ✅ Cross-compilation built-in
- ✅ Package management for client assets
- ✅ Consistent build across platforms

---

## 🧪 Testing with Bazel

Currently, E2E tests are run with Playwright/Node.js. To add Go unit tests:

```bash
# Add test to BUILD.bazel
load("@io_bazel_rules_go//go:def.bzl", "go_test")

go_test(
    name = "api_test",
    srcs = ["session_test.go"],
    embed = [":api"],
)

# Run tests
bazel test //server/wayframe-server/api:api_test
```

---

## 📊 Build Output Locations

| Target | Output Path |
|--------|-------------|
| Dev binary | `bazel-bin/server/wayframe-server/retronium-dev_/retronium-dev` |
| ARM64 binary | `bazel-bin/server/wayframe-server/retronium_/retronium` |
| AMD64 binary | `bazel-bin/server/wayframe-server/retronium-amd64_/retronium-amd64` |
| Client tar | `bazel-bin/client_tar.tar` |

---

## ✅ Verification

Bazel build was verified on Windows:
```
$ bazel build //server/wayframe-server:retronium-dev
INFO: Build completed successfully, 19 total actions

$ ls bazel-bin/server/wayframe-server/retronium-dev_/
retronium-dev.exe
```

---

## 📞 Next Steps

1. **Add Go unit tests** - Create `*_test.go` files and add `go_test` rules
2. **Enable caching** - Configure remote cache for faster CI builds
3. **Add Gazelle** - Use `bazel run //:gazelle` to auto-generate BUILD files
4. **Consider bzlmod** - Migrate from WORKSPACE to MODULE.bazel (Bazel 7+)

---

## 🎯 Summary

The Bazel build system is now fully configured for:
- ✅ Go server compilation (multi-arch)
- ✅ Client asset packaging
- ✅ CI/CD integration
- ✅ Docker container builds
- ✅ Cross-platform development

All GitHub Actions workflows have been updated to use Bazel for builds.

