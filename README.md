# bwdc-cli in Docker (LDAP-Sync, rein Env-Var-gesteuert)

## Setup

```bash
cp .env.example .env
# .env mit echten Werten befüllen
docker compose up -d --build
docker compose logs -f
```

Der Container:
1. loggt sich beim Start mit `BW_CLIENTID` / `BW_CLIENTSECRET` ein,
2. baut die interne `data.json` komplett aus den Env-Variablen (LDAP-Verbindung, Attribute, User-/Gruppen-Filter),
3. setzt das LDAP-Bind-Passwort sicher über `bwdc config ldap.password --secretenv`,
4. führt einmalig `bwdc test` aus (zeigt in den Logs, wer synchronisiert würde),
5. läuft danach dauerhaft in einer Schleife und führt alle `SYNC_INTERVAL_MINUTES` einen echten `bwdc sync` aus.

## Der User-Filter

`SYNC_USER_FILTER` ist ein normaler LDAP-Filter-Ausdruck. Beispiele:

```
# Nur Mitglieder einer bestimmten Gruppe
(&(objectClass=inetOrgPerson)(memberOf=cn=bitwarden-users,ou=groups,dc=example,dc=com))

# Nur aktive Mitarbeiter (kein Deaktivierungs-Flag gesetzt)
(&(objectClass=inetOrgPerson)(!(employeeStatus=inactive)))
```

**Wichtig:** Ohne Filter versucht bwdc, *alle* LDAP-User zu synchronisieren. Übersteigt das euer Bitwarden-Seat-Limit, schlägt der Sync ohne aussagekräftige Fehlermeldung fehl.

## Wichtige Einschränkungen (bitte vor Produktivbetrieb lesen)

- **Kein offizielles Docker-Image**: Bitwarden pflegt selbst keinen Container für `bwdc` (das wurde im Projekt explizit so entschieden). Dieses Setup lädt das offizielle Linux-Release-Binary herunter und wrappt es.
- **Secrets liegen als Klartext im Volume**: Ohne OS-Keychain (im Container nicht verfügbar) speichert `bwdc` Passwörter/Tokens plaintext in `/data/data.json` (`BITWARDENCLI_CONNECTOR_PLAINTEXT_SECRETS=true`). Das Docker-Volume entsprechend absichern (Dateisystem-Berechtigungen, Backup-Verschlüsselung, keine Secrets in Log-Ausgaben teilen).
- **`directory 0` = LDAP/AD**: Der Index für den Directory-Typ (0 = "Active Directory / jede andere LDAP-Directory", das `LDAP_AD`-Flag unterscheidet dann zwischen AD und generischem LDAP) basiert auf reverse-engineerten Community-Quellen (GitHub Issues) und dem `bwdc`-Quellcode, nicht auf offizieller Doku für diesen exakten Wert. Nach dem ersten Start unbedingt mit `docker compose exec bwdc bwdc test --pretty` prüfen, ob die erwarteten User/Gruppen zurückkommen.
- **Keine eingebaute Sync-Schleife in bwdc selbst**: Die CLI kennt nur einen einmaligen `bwdc sync`. Das Intervall-Handling (`SYNC_INTERVAL_MINUTES`) übernimmt das `entrypoint.sh`-Script per `sleep`-Schleife, nicht bwdc selbst.
- **Versionsstand**: `BWDC_VERSION` im `compose.yml`-Build-Arg zeigt aktuell auf `2026.4.0`. Neue Releases: https://github.com/bitwarden/directory-connector/releases – Feldnamen in `data.json` können sich zwischen größeren Versionssprüngen ändern.

## Alle verfügbaren Env-Variablen

Siehe `.env.example` – jede dort gesetzte Variable ist im `compose.yml` verdrahtet, es muss also nach der Ersteinrichtung keine Datei mehr manuell im Container editiert werden.
