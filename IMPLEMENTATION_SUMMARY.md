# Retronium Docker P2P Testing Setup - Implementation Summary

## Overview
Complete Docker-based testing infrastructure for isolated P2P connectivity testing with self-hosted WebRTC servers.

## What Was Implemented

### 1. Self-Hosted Infrastructure (No External Dependencies)

#### PeerJS Signaling Server
- **File**: `server/peerjs-server.js`
- **Port**: 9000 (signaling) + 9001 (health check)
- **Purpose**: Replaces PeerJS cloud service for peer discovery
- **Docker**: `server/Dockerfile.peerjs`

#### Coturn STUN/TURN Server  
- **Image**: `coturn/coturn:4.6`
- **Ports**: 3478 (STUN/TURN), 5349 (TLS)
- **Purpose**: Replaces Google STUN servers for NAT traversal
- **Config**: `server/turnserver.conf`
- **Credentials**: username=`retronium`, password=`retronium123`

#### Nginx Web Server
- **Image**: `nginx:alpine`
- **Port**: 8080
- **Purpose**: Serves the Retronium app
- **Config**: `server/nginx.conf`

### 2. Isolated Browser Test Containers

#### Test Infrastructure
- **Base Image**: `mcr.microsoft.com/playwright:v1.58.2-jammy` (SHOULD BE)
- **Browser Engine**: Chromium (headless)
- **Test Script**: `tests/e2e-peer-test.js`
- **Dockerfile**: `tests/Dockerfile.browser`
- **Dependencies**: `tests/package.json` (Playwright 1.58.2)

#### Two Test Roles
1. **browser-host** - Creates session, waits for client, exchanges cards
2. **browser-client** - Joins session, exchanges cards with host

### 3. Network Topology
```
Docker Network: 172.28.0.0/16
├── peerjs-server  (172.28.0.10)
├── coturn         (172.28.0.11)
├── webserver      (172.28.0.12)
├── browser-host   (172.28.0.20)
└── browser-client (172.28.0.21)
```

### 4. App Configuration (app.js)

Added `RETRONIUM_CONFIG` that auto-detects environment:
- **Local/Docker**: Uses `peerjs-server` + `coturn`
- **Cloud/Production**: Falls back to PeerJS cloud + Google STUN
- **Override**: URL param `?useLocalServers=true/false`

### 5. Test Output (AI-Parsable JSON)

Results written to:
- `test-results/host-result.json`
- `test-results/client-result.json`

Format:
```json
{
  "role": "host|client",
  "timestamp": "2026-02-07T...",
  "success": true|false,
  "steps": [{step, success, details}],
  "errors": [{context, message}],
  "cardsExchanged": true|false,
  "sessionId": "...",
  "connectionInfo": {...},
  "finalState": {...}
}
```

### 6. Test Runner Scripts
- **Windows**: `run-tests.bat`
- **Linux/macOS**: `run-tests.sh`

## Current Issue: Playwright Version Mismatch

### Problem
The browser containers are still using the old Playwright base image (v1.41.0) even though:
1. `tests/Dockerfile.browser` was updated to `v1.58.2-jammy`
2. `tests/package.json` was updated to `playwright: "1.58.2"`
3. Images were rebuilt with `--no-cache`

### Error Message
```
Executable doesn't exist at /ms-playwright/chromium_headless_shell-1208/...
current: mcr.microsoft.com/playwright:v1.41.0-jammy
required: mcr.microsoft.com/playwright:v1.58.2-jammy
```

### Docker Compose Logs Show
```
[browser-client] load metadata for mcr.microsoft.com/playwright:v1.41.0-jammy
```

This indicates Docker Compose is still referencing v1.41.0 despite file changes.

### Possible Causes
1. **File not saved**: The editor may not have persisted changes to disk
2. **Docker cache**: Aggressive layer caching despite `--no-cache`
3. **Compose cache**: Docker Compose may cache the Dockerfile separately
4. **Image cache**: Old images may still exist with the same tags

### Next Steps to Resolve

1. **Verify file contents on disk**:
   ```bash
   cat tests/Dockerfile.browser
   ```
   Should show: `FROM mcr.microsoft.com/playwright:v1.58.2-jammy`

2. **Remove all related Docker images**:
   ```bash
   docker rmi retronium-browser-host retronium-browser-client
   docker rmi mcr.microsoft.com/playwright:v1.41.0-jammy
   docker rmi mcr.microsoft.com/playwright:v1.58.2-jammy
   ```

3. **Clear Docker build cache**:
   ```bash
   docker builder prune -af
   ```

4. **Rebuild from scratch**:
   ```bash
   docker compose build --no-cache --pull browser-host browser-client
   ```

5. **Run tests**:
   ```bash
   ./run-tests.bat
   ```

## Architecture Benefits

✅ **No external dependencies** - Fully self-contained  
✅ **Isolated network** - True P2P testing without internet  
✅ **AI-parsable results** - Structured JSON output  
✅ **Reproducible** - Docker ensures consistent environment  
✅ **Self-hosted STUN/TURN** - No reliance on Google infrastructure  
✅ **Auto-configuration** - App detects local vs cloud automatically  

## Files Created/Modified

### New Files
- `docker-compose.yml`
- `server/Dockerfile.peerjs`
- `server/peerjs-server.js`
- `server/turnserver.conf`
- `server/nginx.conf`
- `tests/Dockerfile.browser`
- `tests/package.json`
- `tests/e2e-peer-test.js`
- `run-tests.bat`
- `run-tests.sh`
- `.dockerignore`

### Modified Files
- `app.js` - Added RETRONIUM_CONFIG with auto-detection
- `README.md` - Added Docker testing and self-hosted infrastructure docs
- `.gitignore` - Added test-results/*.json

## Documentation

Full instructions added to README.md covering:
- Docker-based E2E testing
- Self-hosted infrastructure setup
- Configuration options
- Test result format
- Security notes (coturn credentials)

---

**Status**: Infrastructure complete, blocked on Playwright version mismatch in Docker images.

