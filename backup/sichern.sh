#!/bin/sh
# Sichert n8n nach /opt/n8n/sicherung: Volume (Datenbank, config mit Encryption Key) samt compose.yml und n8n.env.
# Hält n8n dafür kurz an, damit SQLite nicht mitten im Schreiben kopiert wird, und startet es auch nach einem Fehler
# oder Abbruch wieder. Einstieg ist n8n-sicherung.service; die Sperre sicherung.lock teilt es mit abholen.sh.
# Ausgabe: Pfad des Archivs. Exitcode 0 bei Erfolg, 1 bei Fehler (dann bleibt kein Archiv liegen), 2 wenn schon eine läuft.
set -u
umask 077
cd /opt/n8n || exit 1
mkdir -p sicherung && chmod 700 sicherung || exit 1
exec 9>sicherung/sicherung.lock
flock -n 9 || { echo "Es läuft schon eine Sicherung" >&2; exit 2; }
daten=/var/lib/docker/volumes/n8n_n8n-data/_data
# Platz vorab prüfen: gepackt wird höchstens so viel wie die Daten, dazu 100 MB Reserve.
bedarf=$(( $(du -sk "$daten" | cut -f1) + 102400 ))
frei=$(df -Pk sicherung | awk 'NR==2 {print $4}')
[ "$frei" -gt "$bedarf" ] || { echo "Zu wenig Platz: $frei KB frei, $bedarf KB nötig" >&2; exit 1; }
ziel="sicherung/n8n-$(date +%Y-%m-%d_%H%M%S).tgz"
teil=$(mktemp sicherung/.teil.XXXXXX) || exit 1

starten() {
  docker compose start n8n >/dev/null 2>&1 || { sleep 10; docker compose start n8n >/dev/null 2>&1; } || return 1
  for i in $(seq 1 45); do
    [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:5678/healthz/readiness)" = 200 ] && return 0
    sleep 2
  done
  return 1
}
# Nach dem Anhalten startet n8n in jedem Fall wieder, auch bei systemctl stop während tar.
trap 'rm -f "$teil"; starten' EXIT
trap 'exit 1' INT TERM HUP

docker compose stop n8n >/dev/null 2>&1 || exit 1
tar czf "$teil" -C "$(dirname "$daten")" _data -C /opt/n8n compose.yml n8n.env || exit 1
trap - EXIT
starten || { echo "n8n ist nach der Sicherung nicht bereit" >&2; rm -f "$teil"; exit 1; }
tar tzf "$teil" >/dev/null && mv "$teil" "$ziel" || { rm -f "$teil"; echo "Sicherung gescheitert" >&2; exit 1; }
echo "$ziel"
# Auf dem Gerät bleiben die 7 jüngsten Archive, ältere liegen auf dem zweiten Rechner. Ein Fehler hier lässt die Sicherung gelten.
ls -1t sicherung/n8n-*.tgz | tail -n +8 | xargs -r rm -f -- || echo "Alte Archive nicht entfernt" >&2
exit 0
