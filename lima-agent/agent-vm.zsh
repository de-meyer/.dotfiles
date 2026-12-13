# Hilfsfunktionen für die Agent-VM (Lima + Ansible)
# Einbinden in ~/.zshrc:   source ~/dotfiles/lima-agent/agent-vm.zsh
#
# Regel: Ansible provisioniert NUR frische VMs. Sobald jemand in der VM war
# (agent-claude, agent-shell), gilt sie als "tainted" und wird nie wieder
# provisioniert – Änderungen nur über agent-reset.
#
# Zustand liegt auf dem Mac in ~/.lima/<vm>/ – dort kann die VM nicht schreiben,
# und "limactl delete" räumt es automatisch mit weg:
#   .provisioned  Playbook erfolgreich gelaufen
#   .tainted      Agent oder Shell war in der VM

AGENT_VM_NAME="agent"
AGENT_VM_DIR="${0:A:h}"                       # Ordner dieser Datei
AGENT_VM_YAML="$AGENT_VM_DIR/agent.yaml"
AGENT_VM_PLAYBOOK="$AGENT_VM_DIR/ansible/playbook.yml"

# "lima" ohne Namen landet in der Agent-VM statt in "default"
export LIMA_INSTANCE="$AGENT_VM_NAME"

# ── intern ──────────────────────────────────────────────────────────

_agent_state()  { echo "$HOME/.lima/$AGENT_VM_NAME"; }
_agent_exists() { limactl list --format '{{.Name}}' 2>/dev/null | grep -qx "$AGENT_VM_NAME"; }
_agent_status() { limactl list "$AGENT_VM_NAME" --format '{{.Status}}' 2>/dev/null; }
_agent_taint()  { touch "$(_agent_state)/.tainted"; }

_agent_provision() {
  local state; state="$(_agent_state)"
  if [[ -f "$state/.tainted" ]]; then
    echo "✋ VM '$AGENT_VM_NAME' wurde schon benutzt – wird nicht provisioniert. Nutze agent-reset." >&2
    return 1
  fi
  if ! command -v ansible-playbook >/dev/null; then
    echo "ansible-playbook nicht gefunden. Installieren z. B. mit: uv tool install ansible-core" >&2
    return 1
  fi
  echo "▶ Provisioniere '$AGENT_VM_NAME' mit Ansible …"
  ANSIBLE_CONFIG="$AGENT_VM_DIR/ansible/ansible.cfg" \
    ansible-playbook \
      -i "lima-$AGENT_VM_NAME," \
      --ssh-common-args="-F $state/ssh.config" \
      "$AGENT_VM_PLAYBOOK" \
  && touch "$state/.provisioned" \
  && echo "✅ Fertig. Einmalig einloggen: agent-shell → claude → /login"
}

_agent_require_provisioned() {
  if [[ ! -f "$(_agent_state)/.provisioned" ]]; then
    echo "VM '$AGENT_VM_NAME' ist nicht provisioniert. Erst agent-up (oder agent-reset)." >&2
    return 1
  fi
}

# ── Befehle ─────────────────────────────────────────────────────────

# VM anlegen + provisionieren, bzw. nur starten, wenn es sie schon gibt
agent-up() {
  if ! _agent_exists; then
    limactl start --name="$AGENT_VM_NAME" --tty=false "$AGENT_VM_YAML" || return 1
  elif [[ "$(_agent_status)" != "Running" ]]; then
    limactl start "$AGENT_VM_NAME" || return 1
  fi
  # Frisch, aber noch nicht provisioniert (z. B. erster Lauf abgebrochen)? Dann jetzt.
  if [[ ! -f "$(_agent_state)/.provisioned" ]]; then
    _agent_provision
  fi
}

# VM stoppen (gibt CPU/RAM frei, Inhalt bleibt)
agent-down() {
  limactl stop "$AGENT_VM_NAME"
}

# VM wegwerfen und frisch bauen + provisionieren (danach erneut /login)
agent-reset() {
  if _agent_exists; then
    limactl delete --force "$AGENT_VM_NAME" || return 1
  fi
  agent-up
}

# Claude Code im aktuellen Projektordner (Sync-Modus, Review am Ende)
agent-claude() {
  _agent_require_provisioned || return 1
  _agent_taint
  limactl shell --sync . "$AGENT_VM_NAME" claude "$@"
}

# Shell in der VM (macht die VM ebenfalls "tainted")
agent-shell() {
  _agent_require_provisioned || return 1
  _agent_taint
  limactl shell "$AGENT_VM_NAME"
}

# Zustand und Sicherheitsgrenzen prüfen (taint-frei: nur lesende Befehle)
agent-check() {
  local state; state="$(_agent_state)"
  echo "== Zustand =="
  echo "Status:       $(_agent_status)"
  [[ -f "$state/.provisioned" ]] && echo "Provisioniert: ja" || echo "Provisioniert: NEIN"
  [[ -f "$state/.tainted"     ]] && echo "Benutzt:       ja (tainted)" || echo "Benutzt:       nein (frisch)"
  echo "== Mounts laut Konfiguration (erwartet: leer) =="
  grep -A2 '^mounts' "$state/lima.yaml"
  echo "== Host-Dateisysteme in der VM (erwartet: keine) =="
  limactl shell "$AGENT_VM_NAME" sh -c "mount | grep -iE 'virtiofs|9p|sshfs' || echo keine"
  echo "== sudo in der VM (bewusst erlaubt, nur zur Info) =="
  if limactl shell "$AGENT_VM_NAME" sudo -n true 2>/dev/null; then
    echo "erlaubt – die Sicherheitsgrenze ist die VM selbst"
  else
    echo "nicht verfügbar"
  fi
}