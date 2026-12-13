# lima-agent

Disposable Lima VM for Claude Code – with no access to the Mac's files,
provisioned with Ansible.

```
lima-agent/
├── agent.yaml            # Lima: hardware, image, security boundaries
├── agent-vm.zsh          # commands agent-up, agent-claude, …
└── ansible/
    ├── ansible.cfg
    ├── playbook.yml      # base → claude, then verification
    └── roles/
        ├── base/         # packages, automatic security updates
        └── claude/       # install Claude Code + symlink
```

## Prerequisites (one-time)

```bash
brew install lima uv
uv tool install ansible-core      # ansible-core only, no collections needed
ansible --version
```

## Setup (one-time)

```bash
echo 'source ~/dotfiles/lima-agent/agent-vm.zsh' >> ~/.zshrc   # adjust path
source ~/.zshrc

limactl delete --force agent   # remove old, manually created VM
agent-up                       # build VM + provision with Ansible
agent-check                    # check boundaries (no mounts, no host filesystems)
agent-shell                    # once: claude → /login → exit
```

## Daily use

| Command | Effect |
|---|---|
| `agent-up` | Start the VM (or create + provision it) |
| `agent-down` | Stop the VM |
| `agent-claude` | Claude Code in the current project directory (sync mode) |
| `agent-shell` | Shell in the VM |
| `agent-reset` | Throw away the VM, rebuild, reprovision (then `/login` again) |
| `agent-check` | Show state and security boundaries |

## Rules

- **Only fresh VMs get provisioned.** `agent-claude` and `agent-shell` mark the
  VM as used (`~/.lima/agent/.tainted`). After that, nothing provisions it anymore –
  playbook changes ⇒ `agent-reset`.
- **Never run `ansible-playbook` by hand against a used VM.**
- **The agent has sudo in the VM – deliberately.** The boundary is the VM itself
  (no mounts, no access to Mac services, no SSH agent). Therefore:
  treat the VM as completely untrusted, run `agent-reset` regularly, and
  build safeguards (e.g. network filters) only outside the VM.
- **Read the diff when syncing back**, especially build files, before building or
  running anything on the Mac.

## In the project: `.limasyncignore`

```
.git
.env
*.local.yml
application-local.yml
node_modules
build
.gradle
```

Keeps credentials out of the VM and prevents planted Git hooks.
