# Multi-stage Dockerfile for Retronium Server
# Built with Bazel or directly with Go

# =============================================================================
# Build Stage (using Go directly - fallback if Bazel not available)
# =============================================================================
FROM golang:1.21-alpine AS builder

WORKDIR /build

# Copy go mod files first for caching
COPY server/wayframe-server/go.mod server/wayframe-server/go.sum ./
RUN go mod download

# Copy source code
COPY server/wayframe-server/ ./

# Build for the target architecture
ARG TARGETARCH=amd64
RUN CGO_ENABLED=0 GOOS=linux GOARCH=${TARGETARCH} go build -ldflags="-s -w" -o retronium main.go

# =============================================================================
# Production Stage (minimal distroless image)
# =============================================================================
FROM gcr.io/distroless/static:nonroot

WORKDIR /app

# Copy binary from builder
COPY --from=builder /build/retronium /app/retronium

# Expose WebSocket port
EXPOSE 9000

# Run as non-root user
USER nonroot:nonroot

# Health check
HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
    CMD ["/app/retronium", "-health-check"] || exit 1

# Start server
ENTRYPOINT ["/app/retronium"]
CMD ["-port", "9000"]

