#!/usr/bin/env bash
# Uso: ./cliente-curl.sh http://localhost:8080 smollm3-3b "Explica un Pod en una frase"
# El mensaje de sistema fija el idioma: con prompts cortos, SmolLM3 a veces contesta en inglés.
BASE=${1:-http://localhost:8080}; MODEL=${2:-smollm3-3b}; MSG=${3:-"Explica un Pod en una frase"}
curl -s "$BASE/v1/chat/completions" -H 'Content-Type: application/json' \
  -d "{\"model\":\"$MODEL\",\"messages\":[{\"role\":\"system\",\"content\":\"Responde siempre en español.\"},{\"role\":\"user\",\"content\":\"$MSG\"}],\"max_tokens\":80}"
echo
