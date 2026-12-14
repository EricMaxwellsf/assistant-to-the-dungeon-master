package main

import (
	"encoding/json"
	"log"
	"net/http"
	"os"
)

type statusResponse struct {
	Service   string `json:"service"`
	Status    string `json:"status"`
	Neo4j     string `json:"neo4j"`
	Postgres  string `json:"postgres"`
	Redis     string `json:"redis"`
	Ollama    string `json:"ollama"`
	Phase     string `json:"phase"`
}

func envOrDefault(name string, fallback string) string {
	if value := os.Getenv(name); value != "" {
		return value
	}
	return fallback
}

func writeJSON(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(value)
}

func main() {
	mux := http.NewServeMux()

	mux.HandleFunc("/healthz", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	})

	mux.HandleFunc("/api/v1/status", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, statusResponse{
			Service:  "rag-api",
			Status:   "ok",
			Neo4j:    envOrDefault("NEO4J_URI", "not-configured"),
			Postgres: envOrDefault("POSTGRES_HOST", "not-configured"),
			Redis:    envOrDefault("REDIS_HOST", "not-configured"),
			Ollama:   envOrDefault("OLLAMA_HOST", "not-configured"),
			Phase:    "development-on-premises",
		})
	})

	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{
			"name":    "Assistant to the Dungeon Master",
			"health":  "/healthz",
			"status":  "/api/v1/status",
		})
	})

	port := envOrDefault("PORT", "8080")
	log.Printf("rag-api listening on :%s", port)
	log.Fatal(http.ListenAndServe(":"+port, mux))
}
