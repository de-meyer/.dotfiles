# Helper functions for the agent VM (Lima + Ansible)
# Source in ~/.zshrc:   source ~/dotfiles/lima-agent/agent-vm.zsh
#
# Rule: Ansible provisions ONLY fresh VMs. As soon as anyone has been in the VM
# (agent-claude, agent-shell), it counts as "tainted" and is never
# provisioned again – changes only via agent-reset.
#
# State lives on the Mac in ~/.lima/<vm>/ – the VM cannot write there,
# and "limactl delete" cleans it up automatically:
#   .provisioned  playbook ran successfully
#   .tainted      agent or shell has been in the VM

AGENT_VM_NAME="agent"
AGENT_VM_DIR="${0:A:h}"                       # directory of this file
AGENT_VM_YAML="$AGENT_VM_DIR/agent.yaml"
AGENT_VM_PLAYBOOK="$AGENT_VM_DIR/ansible/playbook.yml"

# "lima" without a name lands in the agent VM instead of "default"
export LIMA_INSTANCE="$AGENT_VM_NAME"

# ── internal ────────────────────────────────────────────────────────

_agent_state()  { echo "$HOME/.lima/$AGENT_VM_NAME"; }
_agent_exists() { limactl list --format '{{.Name}}' 2>/dev/null | grep -qx "$AGENT_VM_NAME"; }
_agent_status() { limactl list "$AGENT_VM_NAME" --format '{{.Status}}' 2>/dev/null; }
_agent_taint()  { touch "$(_agent_state)/.tainted"; }

_agent_provision() {
  local state; state="$(_agent_state)"
  if [[ -f "$state/.tainted" ]]; then
    echo "✋ VM '$AGENT_VM_NAME' has already been used – not provisioning. Use agent-reset." >&2
    return 1
  fi
  if ! command -v ansible-playbook >/dev/null; then
    echo "ansible-playbook not found. Install it e.g. with: uv tool install ansible-core" >&2
    return 1
  fi
  echo "▶ Provisioning '$AGENT_VM_NAME' with Ansible …"
  ANSIBLE_CONFIG="$AGENT_VM_DIR/ansible/ansible.cfg" \
    ansible-playbook \
      -i "lima-$AGENT_VM_NAME," \
      --ssh-common-args="-F $state/ssh.config" \
      "$AGENT_VM_PLAYBOOK" \
  && touch "$state/.provisioned" \
  && echo "✅ Done. Log in once: agent-shell → claude → /login"
}

_agent_require_provisioned() {
  if [[ ! -f "$(_agent_state)/.provisioned" ]]; then
    echo "VM '$AGENT_VM_NAME' is not provisioned. Run agent-up (or agent-reset) first." >&2
    return 1
  fi
}

# ── Commands ────────────────────────────────────────────────────────

# Create + provision the VM, or just start it if it already exists
agent-up() {
  if ! _agent_exists; then
    limactl start --name="$AGENT_VM_NAME" --tty=false "$AGENT_VM_YAML" || return 1
  elif [[ "$(_agent_status)" != "Running" ]]; then
    limactl start "$AGENT_VM_NAME" || return 1
  fi
  # Fresh but not yet provisioned (e.g. first run aborted)? Do it now.
  if [[ ! -f "$(_agent_state)/.provisioned" ]]; then
    _agent_provision
  fi
}

# Stop the VM (frees CPU/RAM, contents are kept)
agent-down() {
  limactl stop "$AGENT_VM_NAME"
}

# Throw away the VM and build + provision it fresh (/login again afterwards)
agent-reset() {
  if _agent_exists; then
    limactl delete --force "$AGENT_VM_NAME" || return 1
  fi
  agent-up
}

# Claude Code in the current project directory (sync mode, review at the end)
agent-claude() {
  _agent_require_provisioned || return 1
  _agent_taint
  limactl shell --sync . "$AGENT_VM_NAME" claude "$@"
}

# Shell in the VM (also marks the VM as "tainted")
agent-shell() {
  _agent_require_provisioned || return 1
  _agent_taint
  limactl shell "$AGENT_VM_NAME"
}

# Check state and security boundaries (taint-free: read-only commands)
agent-check() {
  local state; state="$(_agent_state)"
  echo "== State =="
  echo "Status:       $(_agent_status)"
  [[ -f "$state/.provisioned" ]] && echo "Provisioned:  yes" || echo "Provisioned:  NO"
  [[ -f "$state/.tainted"     ]] && echo "Used:         yes (tainted)" || echo "Used:         no (fresh)"
  echo "== Mounts per configuration (expected: empty) =="
  grep -A2 '^mounts' "$state/lima.yaml"
  echo "== Host filesystems in the VM (expected: none) =="
  limactl shell "$AGENT_VM_NAME" sh -c "mount | grep -iE 'virtiofs|9p|sshfs' || echo none"
  echo "== sudo in the VM (deliberately allowed, for info only) =="
  if limactl shell "$AGENT_VM_NAME" sudo -n true 2>/dev/null; then
    echo "allowed – the security boundary is the VM itself"
  else
    echo "not available"
  fi
}