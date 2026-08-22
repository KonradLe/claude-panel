# Claude Panel

Podgląd zużycia Claude Code na komputerze: limity, aktywne sesje i tokeny —
na małym ekranie USB przy biurku oraz w przeglądarce.

---

## Co to pokazuje

**Limity** (oficjalne, nie szacowane): okno 5-godzinne, tygodniowe łączne
i tygodniowe dla Fable — w procentach, z czasem do resetu.

**Sesje** z nazwami: Twoje własne tytuły, a gdy ich nie ma — tytuł nadany
przez model, potem pierwszy prompt, a UUID dopiero w ostateczności.
Stan sygnalizuje kropka:

| Kropka | Znaczenie |
|---|---|
| zielona, miga | sesja pracuje |
| **błękitna, miga** (+ błękitna nazwa) | **czeka na Twoją decyzję** |
| przygaszona zieleń, świeci | sesja skończyła |

**Tokeny** wyjściowe w oknie 5h, a pod spodem **podział na modele w 7 dniach**
— pasek udziałów i legenda (Opus / Sonnet / Fable…). Na dole, bo zmieniają się
wolno. Liczone lokalnie z transkryptów, więc zostają aktualne nawet wtedy, gdy
odczyt limitów się zestarzeje.

> Wcześniej stał tu licznik modelu objętego limitem per-model. Konta bez
> takiego limitu nie dostają z API nazwy modelu, więc wiersz szukał klucza
> `"model"`, nie znajdował go i pokazywał **0** przy realnych milionach
> tokenów.

---

## Sprzęt

Ekran **Turing Smart Screen 3,5" / klon „USBMonitor"**, natywnie **320×480
w pionie**, na porcie szeregowym (`VID_1A86 & PID_5722`, sygnatura
`USB35INCHIPSV2`).

To **nie jest monitor** — system nie widzi go jako ekranu i nie da się na
niego przeciągnąć okna. Obraz wysyła się protokołem szeregowym jako
RGB565 little-endian. Protokół odtworzony z
[turing-smart-screen-python](https://github.com/mathoudebine/turing-smart-screen-python)
(MIT), rewizja A.

Numer portu **nie jest wpisany na sztywno** — `turing.auto_detect()` znajduje
go po sygnaturze sprzętowej, więc zmiana COM (albo `/dev/ttyACM0` →
`/dev/ttyACM1`) po przelogowaniu USB nic nie psuje. Ten sam ekran opisywany
jest inaczej na każdym systemie, więc porównanie idzie po znormalizowanym
napisie:

| System | `hwid` |
|---|---|
| Windows | `USB VID_1A86&PID_5722 ...` |
| Linux | `USB VID:PID=1A86:5722 SER=USB35INCHIPSV2 LOCATION=...` |

Na Linuksie ekran ląduje pod `/dev/ttyACM0` (sterownik `cdc_acm`), a dostęp
do portu ma **grupa `dialout`** — bez niej `open()` kończy się gołym
„Permission denied":

```bash
sudo usermod -aG dialout $USER      # potem wyloguj się i zaloguj
python3 turing.py --list            # wypisze porty i oznaczy ekran
```

👉 **Dokładnie ten ekran, którego używam, kupisz tu: https://temu.to/k/ezbo6d0qn7j**
*(link afiliacyjny — dla Ciebie ta sama cena, dla mnie drobna prowizja.
Każdy klon `1A86:5722` zadziała tak samo.)*

---

## Pliki

| Plik | Rola |
|---|---|
| `server.js` | zbiera dane, serwuje API i stronę na porcie **4747** |
| `public/index.html` | dashboard w przeglądarce |
| `render.py` | rysuje klatkę 320×480 i wysyła na ekran |
| `turing.py` | sterownik ekranu + wykrywanie portu |
| `install.bat` / `install.sh` | instalator (Windows / Linux) |
| `run-server.bat` / `run-screen.bat` | nadzorcy pod Windows — restartują proces po awarii |
| `panel-start.vbs` | Windows: uruchamia oba bez okien konsoli |
| `start.bat` | Windows: ręczne odpalenie samego serwera |
| `run-server.sh` / `run-screen.sh` | to samo pod Linuksem (gdy ktoś nie chce systemd) |
| `panel-start.sh` | Linux: uruchamia oba w tle |
| `usage-cache.json` | ostatni udany odczyt limitów (tworzony automatycznie) |
| `logs/` | logi serwera i ekranu, czyszczone przy starcie |

---

## Skąd biorą się dane

**Limity** — z `https://api.anthropic.com/api/oauth/usage`, czyli tego samego
endpointu, który wywołuje Claude Code. Token OAuth czytany jest z
`~/.claude/.credentials.json` **przy każdym odpytaniu** (dzięki temu sam
podchwytuje odświeżenie tokenu) i **nigdzie nie jest zapisywany ani logowany**;
leci wyłącznie do `api.anthropic.com`.

Zapasowo panel czyta `cachedUsageUtilization` z `~/.claude.json`. Wygrywa
zawsze **świeższy** odczyt, nie źródło. Panel pokazuje wiek danych i ich
pochodzenie („API" albo „plik").

**Uwaga: pod Linuksem tej zapasowej ścieżki NIE MA** — klient nie zapisuje tam
`cachedUsageUtilization`, więc zostaje samo odpytywanie API. Tym bardziej
liczy się to, co niżej.

**Limity są per KONTO, nie per maszyna.** Zużycie z drugiego komputera i ze
zdalnego serwera ląduje w tych samych procentach — i każdy z tych klientów
odpytuje ten sam endpoint, więc łatwiej o `429`.

**Nieaktualny odczyt musi być widoczny.** Zdarzyło się na żywo: panel pokazywał
`32%`, konto było na `65%`. Odczyt miał godzinę, bo jedno `429` tuż po
zakończonej pauzie odnawiało backoff na kolejne 30 minut (stary `BACKOFF_MAX`),
a duża cyfra wygląda tak samo pewnie niezależnie od wieku. Zmiany:

- `Retry-After` z odpowiedzi ma pierwszeństwo przed zgadywaniem,
- `BACKOFF_MAX` 30 min → **10 min** (odrzucone zapytanie kosztuje serwer tyle
  co nic, nieaktualny procent kosztuje zaufanie do panelu),
- domyślne odpytywanie 2 min → **3 min**, żeby tych 429 było mniej,
- serwer wystawia w `/api/state` pole `stale` (odczyt starszy niż
  `max(8 min, 3 × interwał)`), a **ekran i dashboard czytają to samo pole**:
  bursztynowy pasek „DANE SPRZED n min", wygaszony blok limitów, wiek
  w nagłówku na bursztynowo.

Liczniki tokenów na dole zostają jasne — liczone są lokalnie z transkryptów
i są aktualne niezależnie od API.

**Sesje i tokeny** — z transkryptów w `~/.claude/projects/**/*.jsonl`,
czytanych przyrostowo (serwer pamięta, ile bajtów już przeczytał).
Podkatalogi `subagents/` i `workflows/` należą do sesji-rodzica i doklejają
się do niej jako licznik agentów.

---

## Częstotliwości

| Co | Jak często |
|---|---|
| tick animacji stworka | 0,3 s |
| miganie kropek | 0,6 s |
| przeglądarka | 2 s |
| **odświeżenie danych + diff na ekran** | **2 s** |
| skan transkryptów | 4 s |
| licznik procesów | 10 s |
| **odpytanie API o limity** | **120 s** |

## Rysowanie przyrostowe (od 2026-08-04)

Pełna klatka (300 KB = ~3 s przy ~100 KB/s kabla) idzie **tylko** na start
i po reconnect. Potem `dirty_rects()` porównuje nową klatkę z modelem tego,
co wisi na ekranie (`model` w `main()`), i wysyła wyłącznie zmienione
prostokąty — typowa zmiana to **~200 B zamiast 307 200 B**. Gdy zmiana
przekracza 45% ekranu (np. pojawienie się banera przesuwa cały układ),
idzie pełna klatka.

Strefa `MASCOT_ZONE` w nagłówku jest **wyłączona z diffa** — jedynym jej
pisarzem jest animacja stworka. Po każdej pełnej klatce stworek dostaje
`force = True`, bo baza rysuje jego strefę pustą.

## Stworek (nagłówek)

Pikselowa maskotka (siatka 2×2 px) zamiast napisu CLAUDE:

| Stan | Kiedy | Wygląd |
|---|---|---|
| śpi | tokeny ≈ 0 i nic nie pracuje | leży, „Z" nad głową |
| stoi | sesja pracuje, tokeny nie lecą | mruga co ~3 s |
| chodzi/biega | tokeny lecą (tempo z okna 90 s) | 1–4 px/tick, przy biegu kurz |
| czeka | sesja w stanie „czeka" | stoi, miga błękitnym dymkiem „!" |
| + pot | najgorszy limit ≥ 85% | pomarańczowe krople przy głowie |

Tempo tokenów liczone z przyrostu `window5h.out` w oknie 90 s (spadki —
przesuwanie się okna, resety — obcinane do zera). Każdy tick wysyła tylko
mały prostokąt (unia starej i nowej pozycji, ~2–4 KB), nigdy pełną klatkę.

---

## Autostart

**Windows.** Skrót **„Claude Panel"** w `shell:startup` wskazuje na
`panel-start.vbs`. Ten uruchamia oba nadzorcze `.bat` bez okien konsoli;
każdy trzyma swój proces w pętli i podnosi go po 5 sekundach, gdyby padł.

Zatrzymanie: usuń skrót z Autostartu i ubij procesy (`node`, `python`
i dwa `cmd`).

**Linux.** `install.sh` zakłada dwie usługi użytkownika systemd —
`claude-panel-server` i `claude-panel-screen` (`Restart=always`,
`RestartSec=5`, więc nadzorcze skrypty są zbędne):

```bash
systemctl --user status claude-panel-screen
journalctl --user -u claude-panel-screen -f
systemctl --user disable --now claude-panel-server claude-panel-screen
sudo loginctl enable-linger $USER    # ma chodzić bez zalogowanej sesji
```

Usługi ekranu **nie wolno** zabijać twardo — dlatego `KillSignal=SIGTERM`
i obsługa sygnału w `render.py` (patrz niżej). `systemctl --user stop`
kończy pętlę między zapisami, w praktyce w ~100 ms.

---

## Zmienne środowiskowe

| Zmienna | Działanie |
|---|---|
| `PANEL_PORT` | port serwera (domyślnie 4747) |
| `PANEL_BIND` | adres nasłuchu (domyślnie `127.0.0.1`; `0.0.0.0` = dostęp z sieci) |
| `PANEL_USAGE_POLL_MS` | częstotliwość odpytywania API (domyślnie 180000) |
| `PANEL_NO_API=1` | wyłącza odpytywanie API, zostaje samo czytanie pliku |
| `PANEL_LANG` | język ekranu (`pl` / `en`) |

---

## Bezpieczeństwo

Na porcie 4747 widać **tytuły sesji, ścieżki projektów i nazwę konta**,
a `/api/hook` przyjmuje POST-y bez uwierzytelnienia. Stąd:

- **nasłuch tylko na pętli zwrotnej** (`127.0.0.1`), otwarcie na sieć wyłącznie
  świadomie przez `PANEL_BIND=0.0.0.0`;
- **kontrola nagłówka `Host`** — sama polityka same-origin nie broni przed
  *DNS rebinding*: złośliwa strona ustawia swojej domenie adres `127.0.0.1`
  i po chwili czyta z panelu jako „swoje" źródło. Dla przeglądarki to ta sama
  nazwa, ale nagłówek `Host` niesie już domenę napastnika — i to go zatrzymuje;
- **kontrola `Origin` na `/api/hook`** — dowolna otwarta strona mogłaby wysłać
  POST na `127.0.0.1` i podrzucić fałszywy meldunek („Claude czeka"). Przeglądarka
  dołącza wtedy `Origin`, a `curl` z hooka Claude Code nie dołącza go wcale;
- **odrzucanie `Sec-Fetch-Site: cross-site`** — druga warstwa tego samego;
- **mapa meldunków jest sprzątana** (TTL + limit 200 wpisów) i przycinane są
  długości pól — kluczem jest `session_id` z ciała żądania, więc bez tego
  rosłaby bez końca;
- **tytuły sesji i nazwy projektów uciekają przez `esc()`** przed wstawieniem
  do `innerHTML` — to tekst pisany przez człowieka i model, nie da się założyć,
  że nie ma w nim `<`;
- **serwowanie plików statycznych** normalizuje ścieżkę i porównuje z katalogiem
  `public/` **razem z separatorem** — samo `startsWith(PUBLIC)` przepuszczało
  katalog siostrzany o nazwie zaczynającej się tak samo (`public-cokolwiek`).

Token OAuth nie pojawia się w `/api/state` ani w logach.

---

## Pułapki, które już kosztowały czas

**Ekran nie jest monitorem.** Żadna metoda „przeciągnij okno" nie zadziała.

**Wypięcie USB unieważnia uchwyt portu na zawsze.** Pętla otwierająca port raz
przy starcie wpada w nieskończoną serię błędów „Urządzenie nie rozpoznaje
polecenia". Dlatego `ScreenLink` przy błędzie zrywa połączenie i buduje je od
nowa — **razem z orientacją i jasnością**, które ekran gubi po odcięciu
zasilania, oraz z wymuszeniem pełnej klatki (samo miganie kropek nie odbuduje
pustego ekranu).

**Świeży odczyt limitów tylko w pamięci = procent potrafi się cofnąć.** Po
restarcie serwera nowsza wartość znikała i panel wracał do starszego pliku,
pokazując spadek zużycia, którego nie było. Stąd `usage-cache.json`.

**Endpoint zużycia potrafi odpowiedzieć HTTP 429.** Po odmowie panel czeka
coraz dłużej (2, 4, 8… do 30 min) i jawnie przełącza się na plik, żółcąc wiek
danych. Pauza jest sprawdzana **przed** licznikiem czasu — inaczej po jej
końcu trzeba by odczekać jeszcze całe okno 120 s.

**Zmiana w `render.py` nie działa, dopóki nie ubijesz pętli.** Działający
proces nadpisuje `preview.png` starą wersją co kilka sekund. Ubij `python`,
nadzorca podniesie go z nowym kodem.

**Nie migaj przez przerysowywanie całej klatki.** Pełny obraz to 300 KB
i ~3 s transmisji. Kropki migają jako kwadraciki 16×16 (512 bajtów).

**Twardy kill w połowie DISPLAY_BITMAP desynchronizuje parser ekranu.**
Urządzenie czeka na brakujące piksele i zjada kolejne komendy jako dane —
śmieci na ekranie, a model w RAM kłamie, że klatka wisi. Dlatego:
(a) zatrzymanie pętli TYLKO przez utworzenie pliku `stop.flag` (wychodzi
łagodnie między zapisami), (b) `Turing.resync()` przy każdym connect wysyła
pełną klatkę zer — najgorszy zaległy licznik to 307 199 bajtów, więc po tym
parser NA PEWNO jest w trybie komend, niezależnie od przesunięcia ramki.

**`write_timeout` na porcie jest obowiązkowy.** Bez niego zawieszony ekran
(rtscts!) blokuje `write()` na zawsze — proces żyje, nadzorca nie reaguje,
panel martwy do restartu komputera. Z timeoutem (5 s) write rzuca wyjątek
i ScreenLink robi reconnect.

**Próg pełnej klatki wysoko (0.85).** Pełna klatka to ~3 s blokady petli;
prostokąty do ~85% ekranu i tak kosztują mniej.

**Zatrzymanie musi być MIĘDZY zapisami.** `stop.flag` załatwiał to pod
Windows, ale systemd zatrzymuje usługę sygnałem TERM — domyślnie w losowym
momencie, także w połowie bitmapy, co rozjeżdża parser ekranu i zostawia na
nim śmieci. `render.py` przechwytuje więc TERM/INT/HUP: handler tylko podnosi
flagę, a pętla wychodzi po skończeniu bieżącej łatki. Powtórzony sygnał
przywraca zachowanie domyślne i kończy proces natychmiast — inaczej Ctrl+C
w trakcie długiego zapisu wyglądałby na zawieszenie.

**Kroje pisma szuka się po ROLI, nie po nazwie pliku.** `C:/Windows/Fonts/segoeui.ttf`
nie istnieje poza Windows, a `ImageFont.load_default()` (awaryjny bitmapowy
font) rozwalał cały układ. Role `bold` / `semibold` / `regular` mają listę
kandydatów per system (Segoe UI → Noto Sans → Liberation → DejaVu); układ
mierzy szerokość tekstu w locie, więc inna szerokość kroju nie rozjeżdża
ekranu — napisy same się przycinają. Indeks katalogów z fontami budowany jest
**raz i dopiero po nieudanym sprawdzeniu wprost** — wersja „przemieć
`/usr/share/fonts` dla każdej nazwy" szukała `segoeuib.ttf` po całym drzewie
przy każdym starcie.

**`127.0.0.1`, nigdy `localhost`.** Windows dla `localhost` próbuje najpierw
IPv6 `::1`, na którym serwer NIE słucha (bind na 0.0.0.0 = tylko IPv4),
i każde żądanie łapie ~2 s kary zanim spadnie na IPv4. Objaw był podstępny:
żadnego błędu, wszystko „działa", tylko pętla ekranu chodziła 15× wolniej
(tick 2,3 s zamiast 0,15 s) i stworek pełzał niezauważalnie. Diagnoza
wyłącznie przez profilowanie per-komponent: fetch() 2063 ms vs reszta <20 ms.

**Porcje zapisu na port muszą być DUŻE (64 KB).** Referencyjna biblioteka
dzieli dane na `szerokość×8` bajtów — przy wąskiej łatce stworka to
288-bajtowe strzępki, a każdy osobny write na USB (CH34x) ma stały narzut
~25 ms. Efekt: łatka 2,7 KB kosztowała ~280 ms zamiast ~30 ms i animacja
zwalniała ~4×, mimo poprawnego kodu logiki.

**Awaria musi być widoczna.** Strona w przeglądarce po utracie kontaktu
z serwerem przykrywa się nakładką „DANE ZAMROŻONE" z licznikiem sekund.
Wcześniej zostawiała stare liczby wyglądające na aktualne — przy 92%
i statusie krytycznym mogło to wpuścić prosto w ścianę limitu.

---

## Czego brakuje

**Hooki `Notification` / `Stop` / `UserPromptSubmit`** nie są wpięte —
modyfikacja `~/.claude/settings.json` została zablokowana przez zabezpieczenie.
Bez nich **żadna sesja nie wejdzie w stan „czeka"**, więc błękitna kropka
i baner „CLAUDE CZEKA NA CIEBIE" nigdy się nie zapalą, a wszystko miga na
zielono. Serwer ma gotowy endpoint `POST /api/hook`.

Do wklejenia obok istniejących kluczy w `~/.claude/settings.json`
(dla każdego z trzech zdarzeń ta sama komenda):

```json
"hooks": {
  "Notification": [
    { "hooks": [ { "type": "command", "command": "curl.exe -s -m 2 -X POST -H \"Content-Type: application/json\" --data-binary @- http://127.0.0.1:4747/api/hook" } ] }
  ],
  "Stop": [ { "hooks": [ { "type": "command", "command": "curl.exe -s -m 2 -X POST -H \"Content-Type: application/json\" --data-binary @- http://127.0.0.1:4747/api/hook" } ] } ],
  "UserPromptSubmit": [ { "hooks": [ { "type": "command", "command": "curl.exe -s -m 2 -X POST -H \"Content-Type: application/json\" --data-binary @- http://127.0.0.1:4747/api/hook" } ] } ]
}
```

`-m 2` jest obowiązkowe: gdyby panel nie działał, hook bez limitu czasu
**zablokowałby Claude Code przy każdym prompcie**.

Test bez hooków — wyślij zdarzenie ręcznie, podstawiając `sid` z `/api/state`:

```powershell
$b = @{ session_id='<sid>'; hook_event_name='Notification'; cwd='C:\test'; message='test' } | ConvertTo-Json -Compress
Invoke-RestMethod http://localhost:4747/api/hook -Method Post -Body $b -ContentType 'application/json'
```

Sprzątnięcie: to samo z `hook_event_name='Stop'`.

---

## Notatka z pomiarów (dlaczego przyrostowo)

Konwersja pikseli w Pythonie to tylko 0,135 s na klatkę — wąskim gardłem
jest kabel (~100 KB/s), nie procesor. Limitów ani wykrywania sesji ekran
**nie spowalnia** — te idą przez sieć i dysk w procesie Node, zupełnie
osobno od kabla USB.
