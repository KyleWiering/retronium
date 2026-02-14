# Retronium Server

Wayframe-based Go WebSocket server for Retronium retro sessions.

## Architecture

- **main.go**: HTTP server with CORS, health endpoint, and WebSocket upgrade
- **api/session.go**: REST API for creating and joining sessions (in-memory)
- **ws/hub.go**: WebSocket hub for real-time message broadcasting

## Build & Run

### Local Development (native architecture)

```bash
# Using Go directly
cd server/wayframe-server
go mod download
go run main.go -port 9000

# Using Bazel
bazel run //:retronium-dev -- -port 9000
```

### Production Build (ARM64 for EC2 Graviton)

```bash
# Build for linux/arm64
bazel build //:retronium

# Output binary at: bazel-bin/retronium_/retronium
```

### Cross-compile without Bazel

```bash
cd server/wayframe-server
GOOS=linux GOARCH=arm64 go build -o retronium main.go
```

## API Endpoints

### REST API

- **POST /retronium/api/sessions**
  - Create new session
  - Body: `{"username": "string"}`
  - Response: `{"id": "uuid", "hostPeerId": "uuid", "createdAt": "timestamp", ...}`

- **GET /retronium/api/sessions/{id}**
  - Get session details
  - Response: Session object with participants

- **POST /retronium/api/sessions/{id}/join**
  - Join existing session
  - Body: `{"username": "string"}`
  - Response: `{"success": true, "participantId": "uuid", "participants": [...]}`

- **GET /retronium/api/health**
  - Health check
  - Response: `{"status": "ok", "version": "1.0.0"}`

### WebSocket

- **WS /retronium/api/ws?session={id}&user={name}&userId={id}**
  - Real-time bidirectional messaging
  - Messages broadcast to all clients in same session (except sender)
  - Message format: `{"type": "...", "payload": {...}, "from": "userId", "timestamp": "..."}`

## Message Types

Supported WebSocket message types:
- `join` - User joined
- `leave` - User left
- `state` - Full state sync
- `card_added` - New card created
- `card_deleted` - Card removed
- `card_updated` - Card modified
- `group_created` - Group created
- `group_updated` - Group modified
- `vote` - Vote cast
- `phase_changed` - Phase transition
- `participant_added` - New participant
- `participants_sync` - Participant list update
- `heartbeat` - Keep-alive

## Configuration

Environment variables / flags:
- `PORT` or `-port`: HTTP port (default: 9000)

## CORS

Allowed origins (edit `main.go` corsMiddleware):
- `https://retronium.waryway.com`
- `https://waryway.com`
- `http://localhost:8080` (dev)
- `http://localhost:3000` (dev)

## Deployment

See `server/install-ec2.sh` for EC2 setup and systemd configuration.

### Quick Deploy to EC2

```bash
# Build
GOOS=linux GOARCH=arm64 go build -o retronium main.go

# Copy to EC2
scp retronium ubuntu@retronium.waryway.com:/opt/retronium/

# Restart service
ssh ubuntu@retronium.waryway.com 'sudo systemctl restart retronium'
```

## Testing

```bash
# Start server
go run main.go

# Create session
curl -X POST http://localhost:9000/retronium/api/sessions \
  -H "Content-Type: application/json" \
  -d '{"username":"TestUser"}'

# Health check
curl http://localhost:9000/retronium/api/health
```

## Dependencies

- `github.com/google/uuid` - UUID generation
- `github.com/gorilla/websocket` - WebSocket support

## Notes

- Sessions are stored in-memory (no persistence)
- No authentication/authorization (add tokens if needed)
- CORS restricted to specific origins
- WebSocket connections auto-cleanup on disconnect

