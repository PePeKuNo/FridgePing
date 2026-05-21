# CHECKLIST - FridgePing

Ten plik jest główną instrukcją dla repozytorium. Opisuje start od zera, porty, usługi, testy ręczne, przykładowe wyniki oraz wykonane wymagania dodatkowe. Główny wariant uruchomienia to Docker Compose z pliku `docker-compose.yml`.

## 1. Wymagania na komputerze

Przed startem potrzebne są:

- Docker z obsługą `docker compose`,
- wolny port `5173` na komputerze,
- terminal otwarty w katalogu repozytorium.

Sprawdzenie wersji Dockera:

```bash
docker --version
```

Przykładowy wynik z tej maszyny:

```text
Docker version 29.2.1, build a5c7197
```

## 2. Start od zera

W katalogu projektu uruchom:

```bash
docker compose config
docker compose up -d --build
docker compose ps
```

`docker compose config` powinien wypisać poprawną konfigurację bez błędu. Po starcie `docker compose ps` powinien pokazać pięć usług:

- `frontend`,
- `backend`,
- `worker`,
- `postgres`,
- `redis`.

Oczekiwany stan po rozruchu:

- `frontend` działa na porcie hosta `5173`,
- `backend`, `postgres` i `redis` mają status `healthy`,
- `worker` jest uruchomiony i co 10 sekund sprawdza połączenie z PostgreSQL oraz Redisem.

Jeżeli Docker w WSL zgłasza problem z credential helperem, użyj przygotowanego wrappera:

```bash
bash docker-prod-up.sh
docker compose ps
```

## 3. Usługi i porty

| Usługa | Co robi | Obraz | Port na hoście |
| --- | --- | --- | --- |
| `frontend` | Nginx, pliki Reacta i proxy `/api` do backendu | `fridgeping-frontend:1.0.0` | `5173 -> 80` |
| `backend` | API FastAPI | `fridgeping-backend:1.0.0` | brak |
| `worker` | proces pomocniczy sprawdzający PostgreSQL i Redis | `fridgeping-worker:1.0.0` | brak |
| `postgres` | baza danych aplikacji | `postgres:16-alpine` | brak |
| `redis` | statystyki zapytań i licznik dodanych produktów | `redis:7-alpine` | brak |

Z zewnątrz dostępny jest tylko frontend:

```text
http://localhost:5173
```

Backend nie wystawia portu na hosta w wariancie produkcyjnym. Zapytania API idą przez Nginx:

```text
http://localhost:5173/api/...
```

## 4. Sieci, wolumeny i sekret

Compose tworzy trzy sieci:

- `fridgeping_public` - wejście z hosta do frontendu,
- `fridgeping_internal` - komunikacja frontendu, backendu, workera i Redisa,
- `fridgeping_data` - komunikacja backendu i workera z PostgreSQL.

Wolumeny:

- `fridgeping_postgres_data` - dane PostgreSQL,
- `fridgeping_redis_data` - dane Redisa.

Sekret:

- `secrets/postgres_password.txt` jest montowany w kontenerach jako `/run/secrets/postgres_password`.

Hasło do PostgreSQL nie jest wpisane w Dockerfile ani w kod aplikacji.

## 5. Testy ręczne po uruchomieniu

Healthcheck przez Nginx:

```bash
curl http://localhost:5173/api/health
```

Oczekiwany wynik:

```json
{"status":"ok","postgres":true,"redis":true}
```

Dodanie produktu:

```bash
curl -X POST http://localhost:5173/api/items \
  -H "Content-Type: application/json" \
  -d "{\"name\":\"Mleko\",\"quantity\":1,\"expires_at\":\"2026-05-25\"}"
```

Oczekiwany wynik ma status HTTP `201` i wygląda podobnie do:

```json
{"id":1,"name":"Mleko","quantity":1,"expires_at":"2026-05-25","created_at":"2026-05-19T18:00:00.000000Z"}
```

Lista produktów:

```bash
curl http://localhost:5173/api/items
```

Oczekiwany wynik:

```json
[{"id":1,"name":"Mleko","quantity":1,"expires_at":"2026-05-25","created_at":"2026-05-19T18:00:00.000000Z"}]
```

Produkty z krótką datą ważności:

```bash
curl "http://localhost:5173/api/items/expiring?days=7"
```

Oczekiwany wynik: lista produktów, których data ważności mieści się w najbliższych 7 dniach.

Statystyki z Redisa:

```bash
curl http://localhost:5173/api/stats
```

Oczekiwany wynik:

```json
{"total_requests":3,"items_created":1,"top_paths":{"/items":2,"/stats":1}}
```

Wartości liczbowe mogą być inne, bo zależą od liczby wykonanych zapytań.

## 6. Komendy testowe dla konfiguracji i builda

Te komendy zostały sprawdzone lokalnie:

```bash
docker compose config
docker compose -f compose.dev.yaml config
cd frontend
bun run build
```

Wyniki:

- `docker compose config` zakończył się bez błędu i pokazał usługi `frontend`, `backend`, `worker`, `postgres`, `redis`,
- `docker compose -f compose.dev.yaml config` zakończył się bez błędu i pokazał wariant developerski z portami `5173`, `8000`, `5432`, `6379`,
- `bun run build` zakończył się poprawnie, a Vite zbudował pliki w `frontend/dist`.

Przykładowy koniec wyniku `bun run build`:

```text
dist/index.html                   0.39 kB
dist/assets/index-qezQw3cY.css    3.66 kB
dist/assets/index-CmiG0qNV.js   198.61 kB
✓ built
```

## 7. Sprawdzenie izolacji

Brak publicznego portu PostgreSQL w głównym compose:

```bash
docker compose ps postgres
```

Oczekiwany wynik: brak mapowania `5432:5432`.

Sprawdzenie sieci:

```bash
docker network inspect fridgeping_public
docker network inspect fridgeping_internal
docker network inspect fridgeping_data
```

Oczekiwany układ:

- `frontend` jest w `public` i `internal`,
- `backend` jest w `internal` i `data`,
- `worker` jest w `internal` i `data`,
- `postgres` jest tylko w `data`,
- `redis` jest tylko w `internal`.

## 8. Trwałość danych

Po dodaniu produktu zatrzymaj kontenery bez usuwania wolumenów:

```bash
docker compose down
docker compose up -d
curl http://localhost:5173/api/items
```

Oczekiwany wynik: dodany produkt nadal jest na liście, bo PostgreSQL zapisuje dane w wolumenie `fridgeping_postgres_data`.

Nie używaj `docker compose down -v`, jeżeli chcesz zachować dane. Flaga `-v` usuwa wolumeny.

## 9. Tryb developerski

Tryb developerski uruchamia backend z reloadem, frontend przez Vite oraz wystawia PostgreSQL i Redis na hosta:

```bash
docker compose -f compose.dev.yaml up -d --build
docker compose -f compose.dev.yaml ps
```

Porty w trybie developerskim:

| Usługa | Port |
| --- | --- |
| frontend Vite | `5173` |
| backend FastAPI | `8000` |
| PostgreSQL | `5432` |
| Redis | `6379` |

Zatrzymanie trybu developerskiego:

```bash
docker compose -f compose.dev.yaml down
```

Wrapper dla WSL, jeżeli Docker ma problem z credential helperem:

```bash
bash docker-dev-up.sh
```

## 10. Backup i restore

Backup wolumenu PostgreSQL:

```bash
bash backup.sh
```

Restore z wybranego archiwum:

```bash
bash restore.sh backups/fridgeping_postgres_data_YYYYMMDD_HHMMSS.tar.gz
```

Niskopoziomowy backup przez `pg_dump`:

```bash
bash backup-postgres.sh fridgeping-postgres-1 fridgeping fridgeping artifacts/compose-backup.sql
```

Restore przez `psql`:

```bash
bash restore-postgres.sh fridgeping-postgres-1 fridgeping fridgeping artifacts/compose-backup.sql
```

## 11. Wykonane wymagania dodatkowe

W projekcie wykonano:

- reverse proxy w Nginx: frontend obsługuje `/api` i przekazuje ruch do backendu,
- healthchecki dla `backend`, `postgres` i `redis`,
- `depends_on` z warunkiem `service_healthy`,
- osobne sieci `public`, `internal` i `data`,
- brak wystawionych portów dla backendu, PostgreSQL i Redisa w głównym compose,
- named volumes dla PostgreSQL i Redisa,
- Docker secret dla hasła PostgreSQL,
- limity zasobów `cpus` i `mem_limit`,
- rotacja logów `max-size=10m` i `max-file=3`,
- `stop_grace_period` dla frontendu, backendu i workera,
- worker z obsługą `SIGTERM`,
- osobny tryb developerski w `compose.dev.yaml`,
- tagowanie obrazów aplikacji wersją `1.0.0`,
- skrypty do backupu i restore.

## 12. Sprzątanie

Zatrzymanie kontenerów bez kasowania danych:

```bash
docker compose down
```

Pełne sprzątanie razem z wolumenami:

```bash
docker compose down -v
```

Usunięcie obrazów aplikacji, jeżeli trzeba zbudować wszystko od nowa:

```bash
docker image rm fridgeping-frontend:1.0.0 fridgeping-backend:1.0.0 fridgeping-worker:1.0.0
```
