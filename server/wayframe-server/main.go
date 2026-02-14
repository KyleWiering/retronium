package main

import (
	"context"
	"flag"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"retronium/api"
	"retronium/ws"
)

var (
	port    = flag.String("port", "9000", "Port to listen on")
	version = "1.0.0"
)

func main() {
	flag.Parse()

	log.Printf("Starting Retronium server v%s on port %s", version, *port)

	// Create WebSocket hub
	hub := ws.NewHub()
	go hub.Run()

	// Setup HTTP routes
	mux := http.NewServeMux()

	// Health endpoint
	mux.HandleFunc("/retronium/api/health", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusOK)
		w.Write([]byte(`{"status":"ok","version":"` + version + `"}`))
	})

	// API routes
	mux.HandleFunc("/retronium/api/sessions", api.SessionsHandler)
	mux.HandleFunc("/retronium/api/sessions/", api.SessionHandler)

	// WebSocket endpoint
	mux.HandleFunc("/retronium/api/ws", func(w http.ResponseWriter, r *http.Request) {
		ws.HandleConnection(hub, w, r)
	})

	// CORS middleware
	handler := corsMiddleware(mux)

	// Create server
	server := &http.Server{
		Addr:         ":" + *port,
		Handler:      handler,
		ReadTimeout:  15 * time.Second,
		WriteTimeout: 15 * time.Second,
		IdleTimeout:  60 * time.Second,
	}

	// Start server in goroutine
	go func() {
		log.Printf("Server listening on :%s", *port)
		if err := server.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			log.Fatalf("Server error: %v", err)
		}
	}()

	// Wait for interrupt signal
	quit := make(chan os.Signal, 1)
	signal.Notify(quit, syscall.SIGINT, syscall.SIGTERM)
	<-quit

	log.Println("Shutting down server...")

	// Graceful shutdown
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	if err := server.Shutdown(ctx); err != nil {
		log.Fatalf("Server forced to shutdown: %v", err)
	}

	log.Println("Server exited")
}

func corsMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		origin := r.Header.Get("Origin")

		// Allow waryway.com and localhost for development
		allowedOrigins := map[string]bool{
			"https://retronium.waryway.com": true,
			"https://waryway.com":           true,
			"http://localhost:8080":         true,
			"http://localhost:3000":         true,
			"http://127.0.0.1:8080":         true,
		}

		if allowedOrigins[origin] {
			w.Header().Set("Access-Control-Allow-Origin", origin)
		}

		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS")
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization")
		w.Header().Set("Access-Control-Allow-Credentials", "true")

		if r.Method == "OPTIONS" {
			w.WriteHeader(http.StatusOK)
			return
		}

		next.ServeHTTP(w, r)
	})
}
