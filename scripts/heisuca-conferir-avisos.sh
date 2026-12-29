#!/usr/bin/env bash
# Confere o segredo com os servidores que recebem avisos (AVISOS_SERVIDORES): nomes separados por vírgula, sem espaço
# e sem https://. Nunca imprime o valor; cada nome é mascarado no registro do Actions.
set -euo pipefail

valor="${AVISOS_SERVIDORES:-}"
if [ -z "$valor" ]; then
  echo "::error::Falta o segredo HEISUCA_AVISOS_SERVIDORES."
  exit 1
fi
nome='[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+'
if ! [[ "$valor" =~ ^$nome(,$nome)*$ ]]; then
  echo "::error::O segredo HEISUCA_AVISOS_SERVIDORES precisa ser nomes separados por vírgula, sem espaço e sem https://."
  exit 1
fi
IFS=',' read -ra servidores <<<"$valor"
for servidor in "${servidores[@]}"; do
  echo "::add-mask::$servidor"
done
echo "Servidores dos avisos conferidos: ${#servidores[@]}."
