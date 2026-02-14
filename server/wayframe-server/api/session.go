package api

import (
	"encoding/json"
	"log"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"
)

// Session represents a retro session
type Session struct {
	ID           string                 `json:"id"`
	HostPeerId   string                 `json:"hostPeerId"`
	CreatedAt    time.Time              `json:"createdAt"`
	UpdatedAt    time.Time              `json:"updatedAt"`
	Participants []Participant          `json:"participants"`
	State        map[string]interface{} `json:"state,omitempty"`
}

// Participant represents a user in a session
type Participant struct {
	ID       string    `json:"id"`
	Username string    `json:"username"`
	Role     string    `json:"role"`
	JoinedAt time.Time `json:"joinedAt"`
}

// In-memory session store
var (
	sessions   = make(map[string]*Session)
	sessionsMu sync.RWMutex
)

// SessionsHandler handles POST /retronium/api/sessions
func SessionsHandler(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	var req struct {
		Username string                 `json:"username"`
		Metadata map[string]interface{} `json:"metadata,omitempty"`
	}

	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		http.Error(w, "Invalid request body", http.StatusBadRequest)
		return
	}

	if req.Username == "" {
		http.Error(w, "Username is required", http.StatusBadRequest)
		return
	}

	// Create new session
	sessionID := uuid.New().String()
	hostPeerID := uuid.New().String()

	session := &Session{
		ID:         sessionID,
		HostPeerId: hostPeerID,
		CreatedAt:  time.Now(),
		UpdatedAt:  time.Now(),
		Participants: []Participant{
			{
				ID:       hostPeerID,
				Username: req.Username,
				Role:     "moderator",
				JoinedAt: time.Now(),
			},
		},
		State: make(map[string]interface{}),
	}

	// Initialize state
	session.State["currentPhase"] = 1
	session.State["cards"] = []interface{}{}
	session.State["groups"] = []interface{}{}
	session.State["votes"] = make(map[string]interface{})

	sessionsMu.Lock()
	sessions[sessionID] = session
	sessionsMu.Unlock()

	log.Printf("Created session %s for user %s", sessionID, req.Username)

	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(session)
}

// SessionHandler handles GET/POST /retronium/api/sessions/{id}/*
func SessionHandler(w http.ResponseWriter, r *http.Request) {
	// Extract session ID from path
	path := strings.TrimPrefix(r.URL.Path, "/retronium/api/sessions/")
	parts := strings.Split(path, "/")
	if len(parts) == 0 || parts[0] == "" {
		http.Error(w, "Session ID required", http.StatusBadRequest)
		return
	}

	sessionID := parts[0]

	// Handle join action
	if len(parts) > 1 && parts[1] == "join" {
		handleJoin(w, r, sessionID)
		return
	}

	// Handle GET session
	if r.Method == http.MethodGet {
		handleGetSession(w, r, sessionID)
		return
	}

	http.Error(w, "Not found", http.StatusNotFound)
}

func handleGetSession(w http.ResponseWriter, r *http.Request, sessionID string) {
	sessionsMu.RLock()
	session, exists := sessions[sessionID]
	sessionsMu.RUnlock()

	if !exists {
		http.Error(w, "Session not found", http.StatusNotFound)
		return
	}

	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(session)
}

func handleJoin(w http.ResponseWriter, r *http.Request, sessionID string) {
	if r.Method != http.MethodPost {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	var req struct {
		Username string `json:"username"`
	}

	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		http.Error(w, "Invalid request body", http.StatusBadRequest)
		return
	}

	if req.Username == "" {
		http.Error(w, "Username is required", http.StatusBadRequest)
		return
	}

	sessionsMu.Lock()
	defer sessionsMu.Unlock()

	session, exists := sessions[sessionID]
	if !exists {
		http.Error(w, "Session not found", http.StatusNotFound)
		return
	}

	// Add participant
	participantID := uuid.New().String()
	participant := Participant{
		ID:       participantID,
		Username: req.Username,
		Role:     "participant",
		JoinedAt: time.Now(),
	}

	session.Participants = append(session.Participants, participant)
	session.UpdatedAt = time.Now()

	log.Printf("User %s joined session %s", req.Username, sessionID)

	response := map[string]interface{}{
		"success":       true,
		"participantId": participantID,
		"participants":  session.Participants,
	}

	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(response)
}

// GetSession retrieves a session (used by WebSocket)
func GetSession(sessionID string) (*Session, bool) {
	sessionsMu.RLock()
	defer sessionsMu.RUnlock()
	session, exists := sessions[sessionID]
	return session, exists
}

// UpdateSession updates a session (used by WebSocket)
func UpdateSession(sessionID string, updater func(*Session)) bool {
	sessionsMu.Lock()
	defer sessionsMu.Unlock()

	session, exists := sessions[sessionID]
	if !exists {
		return false
	}

	updater(session)
	session.UpdatedAt = time.Now()
	return true
}
