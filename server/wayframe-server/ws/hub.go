package ws

import (
	"encoding/json"
	"log"
	"net/http"
	"sync"
	"time"

	"github.com/gorilla/websocket"
)

var upgrader = websocket.Upgrader{
	ReadBufferSize:  1024,
	WriteBufferSize: 1024,
	CheckOrigin: func(r *http.Request) bool {
		origin := r.Header.Get("Origin")
		// Allow waryway.com and localhost
		allowedOrigins := map[string]bool{
			"https://retronium.waryway.com": true,
			"https://waryway.com":           true,
			"http://localhost:8080":         true,
			"http://localhost:3000":         true,
			"http://127.0.0.1:8080":         true,
		}
		return allowedOrigins[origin]
	},
}

const (
	writeWait      = 10 * time.Second
	pongWait       = 60 * time.Second
	pingPeriod     = (pongWait * 9) / 10
	maxMessageSize = 512 * 1024 // 512KB
)

// Message represents a WebSocket message
type Message struct {
	Type      string                 `json:"type"`
	Payload   map[string]interface{} `json:"payload,omitempty"`
	From      string                 `json:"from,omitempty"`
	Timestamp time.Time              `json:"timestamp"`
}

// Client represents a WebSocket client
type Client struct {
	hub       *Hub
	conn      *websocket.Conn
	send      chan []byte
	sessionID string
	username  string
	userID    string
}

// Hub maintains active clients and broadcasts messages
type Hub struct {
	// Registered clients by session ID
	sessions map[string]map[*Client]bool

	// Register requests from clients
	register chan *Client

	// Unregister requests from clients
	unregister chan *Client

	// Broadcast messages to a session
	broadcast chan *BroadcastMessage

	mu sync.RWMutex
}

// BroadcastMessage wraps a message with session info
type BroadcastMessage struct {
	sessionID string
	message   []byte
	sender    *Client
}

// NewHub creates a new Hub
func NewHub() *Hub {
	return &Hub{
		sessions:   make(map[string]map[*Client]bool),
		register:   make(chan *Client),
		unregister: make(chan *Client),
		broadcast:  make(chan *BroadcastMessage, 256),
	}
}

// Run starts the hub
func (h *Hub) Run() {
	for {
		select {
		case client := <-h.register:
			h.mu.Lock()
			if h.sessions[client.sessionID] == nil {
				h.sessions[client.sessionID] = make(map[*Client]bool)
			}
			h.sessions[client.sessionID][client] = true
			h.mu.Unlock()
			log.Printf("Client %s joined session %s (total: %d)",
				client.username, client.sessionID, len(h.sessions[client.sessionID]))

		case client := <-h.unregister:
			h.mu.Lock()
			if clients, ok := h.sessions[client.sessionID]; ok {
				if _, ok := clients[client]; ok {
					delete(clients, client)
					close(client.send)
					log.Printf("Client %s left session %s (remaining: %d)",
						client.username, client.sessionID, len(clients))

					if len(clients) == 0 {
						delete(h.sessions, client.sessionID)
						log.Printf("Session %s is now empty", client.sessionID)
					}
				}
			}
			h.mu.Unlock()

		case msg := <-h.broadcast:
			h.mu.RLock()
			clients := h.sessions[msg.sessionID]
			h.mu.RUnlock()

			for client := range clients {
				// Don't send message back to sender
				if client == msg.sender {
					continue
				}

				select {
				case client.send <- msg.message:
				default:
					// Client buffer full, close connection
					close(client.send)
					h.mu.Lock()
					delete(h.sessions[msg.sessionID], client)
					h.mu.Unlock()
				}
			}
		}
	}
}

// HandleConnection handles WebSocket connections
func HandleConnection(hub *Hub, w http.ResponseWriter, r *http.Request) {
	sessionID := r.URL.Query().Get("session")
	username := r.URL.Query().Get("user")
	userID := r.URL.Query().Get("userId")

	if sessionID == "" || username == "" {
		http.Error(w, "Session ID and username required", http.StatusBadRequest)
		return
	}

	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		log.Printf("WebSocket upgrade error: %v", err)
		return
	}

	client := &Client{
		hub:       hub,
		conn:      conn,
		send:      make(chan []byte, 256),
		sessionID: sessionID,
		username:  username,
		userID:    userID,
	}

	client.hub.register <- client

	// Start goroutines for read/write
	go client.writePump()
	go client.readPump()
}

// readPump pumps messages from WebSocket to hub
func (c *Client) readPump() {
	defer func() {
		c.hub.unregister <- c
		c.conn.Close()
	}()

	c.conn.SetReadDeadline(time.Now().Add(pongWait))
	c.conn.SetPongHandler(func(string) error {
		c.conn.SetReadDeadline(time.Now().Add(pongWait))
		return nil
	})
	c.conn.SetReadLimit(maxMessageSize)

	for {
		_, message, err := c.conn.ReadMessage()
		if err != nil {
			if websocket.IsUnexpectedCloseError(err, websocket.CloseGoingAway, websocket.CloseAbnormalClosure) {
				log.Printf("WebSocket error: %v", err)
			}
			break
		}

		// Parse message to add metadata
		var msg Message
		if err := json.Unmarshal(message, &msg); err != nil {
			log.Printf("Invalid message format: %v", err)
			continue
		}

		// Add sender info and timestamp
		msg.From = c.userID
		msg.Timestamp = time.Now()

		// Re-encode with metadata
		enrichedMessage, err := json.Marshal(msg)
		if err != nil {
			log.Printf("Failed to encode message: %v", err)
			continue
		}

		// Broadcast to session
		c.hub.broadcast <- &BroadcastMessage{
			sessionID: c.sessionID,
			message:   enrichedMessage,
			sender:    c,
		}
	}
}

// writePump pumps messages from hub to WebSocket
func (c *Client) writePump() {
	ticker := time.NewTicker(pingPeriod)
	defer func() {
		ticker.Stop()
		c.conn.Close()
	}()

	for {
		select {
		case message, ok := <-c.send:
			c.conn.SetWriteDeadline(time.Now().Add(writeWait))
			if !ok {
				// Hub closed the channel
				c.conn.WriteMessage(websocket.CloseMessage, []byte{})
				return
			}

			w, err := c.conn.NextWriter(websocket.TextMessage)
			if err != nil {
				return
			}
			w.Write(message)

			// Add queued messages to current WebSocket message
			n := len(c.send)
			for i := 0; i < n; i++ {
				w.Write([]byte{'\n'})
				w.Write(<-c.send)
			}

			if err := w.Close(); err != nil {
				return
			}

		case <-ticker.C:
			c.conn.SetWriteDeadline(time.Now().Add(writeWait))
			if err := c.conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}
}
