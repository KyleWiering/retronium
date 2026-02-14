# CI/CD Testing Architecture

## GitHub Actions Workflow

### Pull Request Testing Flow

```
┌─────────────────────────────────────────────────────────────┐
│                    Pull Request Created                      │
└─────────────────────┬───────────────────────────────────────┘
                      │
                      ▼
    ┌─────────────────────────────────────────────┐
    │     GitHub Actions: test-p2p.yml            │
    └─────────────────┬───────────────────────────┘
                      │
         ┌────────────┴────────────┐
         │                         │
         ▼                         ▼
┌────────────────────┐    ┌────────────────────┐
│  Job: Self-Hosted  │    │   Job: Cloud       │
│   Infrastructure   │    │  Infrastructure    │
└────────┬───────────┘    └────────┬───────────┘
         │                         │
         ▼                         ▼
┌─────────────────────────────────────────────┐
│  1. Checkout code                           │
│  2. Set up Docker Buildx                    │
│  3. Build test containers                   │
│  4. Run E2E tests                           │
│  5. Extract metrics from JSON               │
│  6. Create HTML visualization               │
│  7. Take screenshot with Chromium           │
│  8. Upload artifacts                        │
└────────┬───────────────────────┬────────────┘
         │                       │
         └───────┬───────────────┘
                 │
                 ▼
    ┌────────────────────────────┐
    │ Job: Report Results to PR  │
    └────────────┬───────────────┘
                 │
                 ▼
    ┌────────────────────────────────────┐
    │ 1. Download all test artifacts     │
    │ 2. Create markdown comment         │
    │ 3. Embed screenshots (base64)      │
    │ 4. Post/Update PR comment          │
    │ 5. Set GitHub Check status         │
    └────────────┬───────────────────────┘
                 │
                 ▼
         ┌───────────────┐
         │  PR Updated   │
         │  with Results │
         └───────────────┘
```

## Test Container Architecture

### Self-Hosted Mode

```
┌──────────────────────────────────────────────────────────┐
│              Docker Network: 172.28.0.0/16               │
│                                                          │
│  ┌──────────────────┐      ┌──────────────────┐        │
│  │  PeerJS Server   │      │  Coturn Server   │        │
│  │  (172.28.0.10)   │      │  (172.28.0.11)   │        │
│  │  Port: 9000      │      │  Port: 3478      │        │
│  └──────────────────┘      └──────────────────┘        │
│           │                         │                    │
│           └────────┬────────────────┘                    │
│                    │                                     │
│           ┌────────┴────────┐                           │
│           │                 │                            │
│  ┌────────▼──────┐ ┌───────▼────────┐                  │
│  │ Browser Host  │ │ Browser Client │                  │
│  │ (172.28.0.20) │ │ (172.28.0.21)  │                  │
│  │ Playwright    │ │ Playwright     │                  │
│  └───────────────┘ └────────────────┘                  │
│           │                 │                            │
│           └────────┬────────┘                           │
│                    │                                     │
│                    ▼                                     │
│          WebRTC P2P Connection                          │
│                                                          │
└──────────────────────────────────────────────────────────┘
```

### Cloud Mode

```
┌──────────────────────────────────────────────────────────┐
│              Docker Network: 172.28.0.0/16               │
│                                                          │
│  ┌────────────────┐         ┌────────────────┐         │
│  │ Browser Host   │         │ Browser Client │         │
│  │ (172.28.0.20)  │         │ (172.28.0.21)  │         │
│  │ Playwright     │         │ Playwright     │         │
│  └────────┬───────┘         └────────┬───────┘         │
│           │                          │                  │
└───────────┼──────────────────────────┼──────────────────┘
            │                          │
            └──────────┬───────────────┘
                       │
                       ▼
            ┌──────────────────────┐
            │   Internet           │
            │  (GitHub Actions)    │
            └──────────┬───────────┘
                       │
         ┌─────────────┴─────────────┐
         │                           │
         ▼                           ▼
┌─────────────────┐        ┌─────────────────┐
│ PeerJS Cloud    │        │ Google STUN     │
│ 0.9.1.peerjs.com│        │ stun.l.google.  │
│ (Signaling)     │        │ com:19302       │
└─────────────────┘        └─────────────────┘
```

## Test Result Flow

```
┌───────────────────┐
│  Docker Test Run  │
└─────────┬─────────┘
          │
          ▼
┌─────────────────────────────────────┐
│  test-results/                      │
│  ├── host-result.json               │
│  └── client-result.json             │
└─────────┬───────────────────────────┘
          │
          ▼
┌─────────────────────────────────────┐
│  Extract Metrics                    │
│  - Steps completed                  │
│  - Connection time                  │
│  - Cards exchanged                  │
│  - Errors                           │
└─────────┬───────────────────────────┘
          │
          ▼
┌─────────────────────────────────────┐
│  Generate HTML Report               │
│  - Styled summary                   │
│  - JSON results                     │
│  - Color-coded status               │
└─────────┬───────────────────────────┘
          │
          ▼
┌─────────────────────────────────────┐
│  Chromium Screenshot                │
│  - Headless browser                 │
│  - 1280x720 PNG                     │
│  - test-screenshot-*.png            │
└─────────┬───────────────────────────┘
          │
          ▼
┌─────────────────────────────────────┐
│  Upload to GitHub                   │
│  - Artifacts (30 day retention)     │
│  - JSON results                     │
│  - Screenshots                      │
│  - Logs                             │
└─────────┬───────────────────────────┘
          │
          ▼
┌─────────────────────────────────────┐
│  Create PR Comment                  │
│  - Status badges (✅/❌)            │
│  - Metrics table                    │
│  - Embedded screenshots (base64)    │
│  - Collapsible JSON details         │
└─────────┬───────────────────────────┘
          │
          ▼
┌─────────────────────────────────────┐
│  GitHub Checks API                  │
│  - Overall pass/fail status         │
│  - Shows on PR status checks        │
│  - Blocks merge if configured       │
└───────────────────────────────────────┘
```

## Files Created

### GitHub Actions Workflow
- `.github/workflows/test-p2p.yml` - Main test workflow

### Docker Configurations
- `docker-compose.yml` - Self-hosted infrastructure
- `docker-compose.cloud.yml` - Cloud infrastructure

### Test Scripts
- `run-tests.sh` - Linux/macOS test runner
- `run-tests.bat` - Windows test runner  
- `run-tests-cloud.bat` - Cloud test runner

### Test Infrastructure
- `tests/Dockerfile.browser` - Playwright browser image
- `tests/e2e-peer-test.js` - E2E test script
- `tests/package.json` - Playwright dependencies

### Server Components (Self-Hosted)
- `server/Dockerfile.peerjs` - PeerJS signaling server
- `server/peerjs-server.js` - Server implementation
- `server/turnserver.conf` - Coturn configuration

## Test Metrics

### Success Criteria

A test is considered successful if:
- ✅ Host completes ≥6 steps
- ✅ Client completes ≥6 steps
- ✅ WebRTC connection established
- ✅ Data exchanged bidirectionally
- ✅ No critical errors

### Measured Metrics

1. **Connection Time**: Time from host session creation to client connection
2. **Steps Completed**: Number of successful test steps
3. **Cards Exchanged**: Whether peer cards were received
4. **Participant Sync**: Both peers visible in participants list
5. **Network Events**: Full log of P2P messages

## Screenshot Examples

### Self-Hosted Test Results
![Self-Hosted](docs/screenshot-example-local.png)

### Cloud Test Results
![Cloud](docs/screenshot-example-cloud.png)

## Troubleshooting CI Tests

### Test Failures

If tests fail in CI:

1. **Check the PR comment** for detailed error messages
2. **Download artifacts** from the workflow run
3. **Review logs** in `test-output-*.log`
4. **Examine JSON results** for error details
5. **Run tests locally** to reproduce

### Common Issues

- **Browser timeout**: Playwright can't launch → Check Docker image
- **Connection timeout**: P2P handshake failed → Check STUN/TURN config
- **Card sync failure**: Phase 1 encryption (expected behavior)
- **Screenshot missing**: Chromium headless issue (non-blocking)

### Re-running Tests

Tests automatically re-run on:
- New commits pushed to the PR branch
- PR re-opened or synchronized
- Manual workflow re-run from Actions tab

## Performance Benchmarks

### Expected Timings (GitHub Actions)

| Phase | Self-Hosted | Cloud |
|-------|-------------|-------|
| Docker build | ~30s | ~20s |
| Test execution | ~10s | ~15s |
| Screenshot capture | ~5s | ~5s |
| Total workflow | ~2min | ~2min |

### Connection Times

| Configuration | Expected |
|--------------|----------|
| Self-hosted (Docker) | 300-500ms |
| Cloud (Internet) | 1000-2000ms |


