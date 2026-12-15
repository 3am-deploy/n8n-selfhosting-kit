# n8n self-hosting kit

A small, self-contained setup for running n8n Community Edition on a mini PC at home, with two watchdog workflows, a reporting sub-workflow and a nightly backup. The detailed guides are written in German:

- Self-hosting n8n on a mini PC: https://3amdeploy.de/n8n-selbst-hosten-mini-pc/
- Watchdog workflows: https://3amdeploy.de/n8n-waechter-dienste-ueberwachen/
- Backup and restore: https://3amdeploy.de/n8n-sichern-und-wiederherstellen/

Code comments are partly in German.

## Layout

### compose/

- `compose.yml`: n8n plus a separate task runner container for Code nodes. Pin both images to the same version. Place it in `/opt/n8n`.
- `n8n.env.example`: settings without secrets. Copy to `n8n.env` and adjust the host name (`n8n.example.lan`).
- `.env.example`: the two secrets (`N8N_ENCRYPTION_KEY`, `N8N_RUNNERS_AUTH_TOKEN`). Copy to `.env`, fill with `openssl rand -hex 32`, `chmod 600`. Keep a copy of the encryption key outside the device, because backups are useless without it.

Start with `docker compose up -d` in `/opt/n8n`.

### workflows/

- `youtrack-meldung.json`: sub-workflow. Receives requests (`aktion` = `melden` or `schliessen`, plus `schluessel`, `titel`, `text`), looks for an open YouTrack issue with that key, creates one or comments and closes it. Instance URL, project and field names are placeholders starting with `YOUR-` (for example `https://YOUR-INSTANCE.youtrack.cloud`, `YOUR-PROJECT-ID`, `YOUR-FIELD-KEY`). Adapt them to your YouTrack project. The state values (`Wartet auf Person`, `Erledigt`) and the priority names are examples as well.
- `waechter-erreichbarkeit.json`: every 15 minutes it requests a list of URLs (edit the `Ziele` node). A target counts as reachable with an HTTP status below 500 within 10 seconds. After two failures in a row it reports, at the first success afterwards it closes the issue.
- `waechter-lebenszeichen.json`: a webhook (`POST /webhook/lebenszeichen` with `{"name": "...", "ergebnis": "ok"|"fehler", "text": "..."}`) plus an hourly check. Jobs such as backups send a heartbeat after each run. If one is missing for more than 26 hours, it reports. The list of senders is in the `Auswerten` node (`SENDER`).

Instead of YouTrack, the sub-workflow could send a mail or a Telegram message. That variant is not included and not tested.

#### Import

1. Import `youtrack-meldung.json` first, create a new Header Auth credential for YouTrack (permanent token in the `Authorization` header as `Bearer <token>`), select it in the nodes `Suche` and `Ausführen`, fill in the placeholders, save and publish the workflow.
2. Import the two watchdog workflows. The workflow ID in the Execute Workflow node does not survive the import: open the node `YouTrack-Meldung` in each watchdog and select the sub-workflow again.
3. Edit the target list and the sender list, then publish both watchdogs.

The exported files contain no credentials, instance IDs or webhook IDs.

### backup/

- `sichern.sh`: stops n8n briefly, packs the data volume together with `compose.yml` and `n8n.env` into `/opt/n8n/sicherung`, starts n8n again and keeps the seven newest archives. Needs `docker`, `flock`, `curl`.
- `n8n-sicherung.service` and `n8n-sicherung.timer`: systemd units that run it every night at 03:00. Copy to `/etc/systemd/system/` and run `systemctl enable --now n8n-sicherung.timer`.
- `abholen.sh`: forced SSH command for a second machine. It prints the newest archive that is younger than 26 hours to stdout, so the second machine can fetch it with `ssh ... > n8n-$(date +%F).tgz`. Register it in `authorized_keys` with `restrict,command="/opt/n8n/abholen.sh"`.

The curl call that sends a heartbeat from the backup script is shown in the monitoring guide (https://3amdeploy.de/n8n-waechter-dienste-ueberwachen/).

## License

MIT, see `LICENSE`.
