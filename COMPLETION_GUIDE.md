# Quick Guide: Complete Server Implementation

## What's Done ✅
- Go server with WebSocket hub (fully functional)
- EC2 deployment workflow (GitHub Actions)
- Frontend: hostSession() and joinSession() converted
- WebSocket connection management
- Configuration auto-detection

## What Needs Finishing 🔧

### 1. Search & Replace in app.js

Replace these patterns:

```javascript
// OLD: Broadcasting to P2P connections
broadcastMessage({ type: 'card_added', card: card });

// NEW: Send via WebSocket
sendMessage({ type: 'card_added', payload: { card: card } });
```

**Files to search**: `app.js`
**Pattern**: `broadcastMessage(`
**Replace with**: `sendMessage({ type: '...', payload: { ... } })`

### 2. Update Participant Functions

```javascript
// OLD
addParticipant(username, state.myPeerId, role, isMe);

// NEW
addParticipant(username, state.userId, role, isMe);
```

**Search for**: `state.myPeerId`  
**Replace with**: `state.userId`

### 3. Remove P2P Setup Functions

**Delete these functions** (they're no longer used):
- `setupConnection(conn)`
- `broadcastState()` - Or convert to send full state via WebSocket

### 4. Update Status Function Calls

Verify all calls to `updateConnectionStatus()` use the new signature:
```javascript
updateConnectionStatus(status, text)
// Examples:
updateConnectionStatus('connected', 'Connected')
updateConnectionStatus('connecting', 'Connecting...')
updateConnectionStatus('disconnected', 'Disconnected')
updateConnectionStatus('error', 'Connection Error')
```

### 5. Remove PeerJS from HTML

In `index.html`, delete:
```html
<script src="https://unpkg.com/peerjs@1.5.2/dist/peerjs.min.js"></script>
```

## Quick Commands

### Test Locally
```bash
# Terminal 1: Start Go server
cd server/wayframe-server
go mod download
go run main.go

# Terminal 2: Serve frontend
python3 -m http.server 8080

# Browser: http://localhost:8080
```

### Deploy to EC2
```bash
# After provisioning EC2 and adding GitHub secrets
git add .
git commit -m "Complete server migration"
git push origin main

# GitHub Actions will auto-deploy
```

### Check Server Health
```bash
curl http://localhost:9000/retronium/api/health
# or
curl https://retronium.waryway.com/retronium/api/health
```

### Test WebSocket
Open browser console and run:
```javascript
// Create session
fetch('http://localhost:9000/retronium/api/sessions', {
  method: 'POST',
  headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify({ username: 'TestUser' })
}).then(r => r.json()).then(console.log);

// Connect WebSocket
const ws = new WebSocket('ws://localhost:9000/retronium/api/ws?session=SESSION_ID&user=TestUser&userId=USER_ID');
ws.onmessage = (e) => console.log('Message:', JSON.parse(e.data));
ws.send(JSON.stringify({ type: 'test', payload: { hello: 'world' } }));
```

## Files Modified So Far

- ✅ `server/wayframe-server/main.go`
- ✅ `server/wayframe-server/api/session.go`
- ✅ `server/wayframe-server/ws/hub.go`
- ✅ `server/wayframe-server/BUILD.bazel`
- ✅ `server/install-ec2.sh`
- ✅ `.github/workflows/deploy-ec2.yml`
- ⚠️ `app.js` (partially updated)

## Files That Need Updates

- ⚠️ `app.js` - Replace remaining `broadcastMessage()` calls
- ⚠️ `index.html` - Remove PeerJS script tag
- ⚠️ `tests/e2e-peer-test.js` - Update for REST API
- ⚠️ `README.md` - Document new architecture

## Verification Checklist

- [ ] Server starts without errors
- [ ] Health endpoint responds
- [ ] Host can create session
- [ ] Client can join session
- [ ] WebSocket connects
- [ ] Cards sync between users
- [ ] Participants list updates
- [ ] Phase changes broadcast
- [ ] No console errors
- [ ] Works on mobile

## Common Issues

**Issue**: "Failed to create session"
**Fix**: Check CORS origins in `main.go` corsMiddleware

**Issue**: "WebSocket connection failed"
**Fix**: Verify WebSocket URL uses correct protocol (ws:// or wss://)

**Issue**: "Cannot send message"
**Fix**: Check WebSocket readyState before sending

**Issue**: "Cards not syncing"
**Fix**: Verify `sendMessage()` calls have correct payload structure

## Next Actions

1. Complete app.js refactoring (~1 hour)
2. Local testing (~30 minutes)
3. Provision EC2 (~15 minutes)
4. Deploy and test (~30 minutes)
5. Update documentation (~15 minutes)

**Total estimated time**: 2-3 hours


