#!/bin/sh
# Erzwungener Befehl des Sicherungsschlüssels vom zweiten Rechner (restrict,command= in /root/.ssh/authorized_keys).
# Gibt das jüngste Archiv aus /opt/n8n/sicherung auf stdout aus. Läuft gerade eine Sicherung (Sperre sicherung.lock
# belegt), verweigert es, statt ein älteres Archiv als neues auszugeben. sichern.sh benennt ein Archiv erst nach
# dem Schreiben um, ein *.tgz ist also immer vollständig.
# Exitcodes: 2 Sicherung läuft, 3 letzte Sicherung fehlgeschlagen oder Zustand nicht lesbar, 4 kein Archiv jünger als 26 Stunden.
set -eu
exec 9>/opt/n8n/sicherung/sicherung.lock
flock -n -s 9 || { echo "Sicherung läuft gerade" >&2; exit 2; }
zustand=$(systemctl show -p ActiveState --value n8n-sicherung.service) || { echo "Zustand der Sicherung nicht lesbar" >&2; exit 3; }
case "$zustand" in
    inactive) ;;
    failed) echo "Letzte Sicherung ist fehlgeschlagen, siehe journalctl -u n8n-sicherung" >&2; exit 3 ;;
    *) echo "Sicherung läuft gerade ($zustand)" >&2; exit 2 ;;
esac
neueste=$(ls -1t /opt/n8n/sicherung/n8n-*.tgz 2>/dev/null | head -n 1)
if [ -z "$neueste" ] || [ -z "$(find "$neueste" -mmin -1560)" ]; then
    echo "Kein Archiv jünger als 26 Stunden in /opt/n8n/sicherung" >&2
    exit 4
fi
exec cat "$neueste"
