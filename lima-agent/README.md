# lima-agent

Wegwerfbare Lima-VM für Claude Code – ohne Zugriff auf Dateien des Macs,
provisioniert mit Ansible.

```
lima-agent/
├── agent.yaml            # Lima: Hardware, Image, Sicherheitsgrenzen
├── agent-vm.zsh          # Befehle agent-up, agent-claude, …
└── ansible/
    ├── ansible.cfg
    ├── playbook.yml      # base → claude, danach Prüfung
    └── roles/
        ├── base/         # Pakete, automatische Sicherheits-Updates
        └── claude/       # Claude Code + Symlink + Plugins (defaults/main.yml)
```

## Voraussetzungen (einmalig)

```bash
brew install lima uv
uv tool install ansible-core      # nur ansible-core, keine Collections nötig
ansible --version
```

## Einrichten (einmalig)

```bash
echo 'source ~/dotfiles/lima-agent/agent-vm.zsh' >> ~/.zshrc   # Pfad anpassen
source ~/.zshrc

limactl delete --force agent   # alte, per Hand angelegte VM entfernen
agent-up                       # VM bauen + mit Ansible provisionieren
agent-check                    # Grenzen prüfen (keine Mounts, keine Host-Dateisysteme)
agent-shell                    # einmalig: claude → /login → beenden
```

## Alltag

| Befehl | Wirkung |
|---|---|
| `agent-up` | VM starten (bzw. anlegen + provisionieren) |
| `agent-down` | VM stoppen |
| `agent-claude` | Claude Code im aktuellen Projektordner (Sync-Modus) |
| `agent-shell` | Shell in der VM |
| `agent-reset` | VM wegwerfen, neu bauen, neu provisionieren (danach erneut `/login`) |
| `agent-check` | Zustand und Sicherheitsgrenzen anzeigen |

## Regeln

- **Nur frische VMs werden provisioniert.** `agent-claude` und `agent-shell` markieren die
  VM als benutzt (`~/.lima/agent/.tainted`). Danach provisioniert nichts mehr –
  Änderungen am Playbook ⇒ `agent-reset`.
- **Nie `ansible-playbook` von Hand gegen eine benutzte VM ausführen.**
- **Der Agent hat sudo in der VM – bewusst.** Die Grenze ist die VM selbst
  (keine Mounts, kein Zugriff auf Mac-Dienste, kein SSH-Agent). Deshalb:
  VM als komplett unsicher behandeln, regelmäßig `agent-reset`, und
  Schutzmaßnahmen (z. B. Netzwerk-Filter) nur außerhalb der VM bauen.
- **Beim Zurück-Sync den Diff lesen**, vor allem Build-Dateien, bevor auf dem Mac
  etwas gebaut oder ausgeführt wird.

## Plugins & Skills

Plugins aus Anthropics offiziellem Marketplace stehen in
`ansible/roles/claude/defaults/main.yml` (`claude_plugins`) und werden bei jeder
Provisionierung installiert. Danach `agent-reset`, damit eine frische VM sie bekommt.

Vor dem Hinzufügen prüfen, was ein Plugin mitbringt (Hooks und MCP-Server laufen als Code):
`claude plugin details <name>`

## Im Projekt: `.limasyncignore`

```
.git
.env
*.local.yml
application-local.yml
node_modules
build
.gradle
```

Hält Zugangsdaten aus der VM fern und verhindert untergeschobene Git-Hooks.