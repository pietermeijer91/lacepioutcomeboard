# LACE PI Outcome Board — instructies voor Claude Code

Gedeeld planningsbord van het LACE-team (het bord gaat over het LACE zelf, niet over een ART): PI-outcomes gekoppeld aan OGSM-doelen, met key results en mijlpalen per iteratie (één rij per outcome), plus check-ins, business value en leerpunten. Gebaseerd op het SAFe PI Outcome Planning Board.

Live: https://pietermeijer91.github.io/lacepioutcomeboard/ — alles wat op `main` staat gaat via GitHub Pages direct live.

## Opbouw
- **Geen build-stap, geen framework.** `index.html` (opmaak), `styles.css`, `app.js` (alle logica, vanilla JS in één IIFE), `config.js` (Supabase-URL en anon key).
- **Supabase** (Postgres + Realtime) via de UMD-build van `@supabase/supabase-js@2.45.4` van jsDelivr. **Wachtwoord, geen persoonlijke accounts**: het startscherm vraagt het teamwachtwoord en logt in met één gedeeld Supabase-account (`boardEmail` in `config.js`; accountwachtwoord = teamwachtwoord + `passwordSuffix`). Na migratie 011 mogen alleen `authenticated`-gebruikers lezen en schrijven; `anon` niets. Nieuwe tabellen dus ook `to authenticated`. Demomodus slaat het wachtwoord over; `index.html?demo&login` test het wachtwoordscherm (wachtwoord `LACE`). Zet nooit een `service_role`-key in de code.
- **Datamodel** (zie `supabase/schema.sql`):
  - `outcomes`: titel, `sort_order`, `hypothesis` (bestaat nog in de data maar wordt niet meer getoond of getoetst: outcome, key results en mijlpalen met leerpunten dekken het al), `commitment` (`committed`/`stretch`), `bv_planned`, `bv_actual`, en JSON-velden `krs` (`{id,text,kind,curve,start,target,current,unit}`; `curve` = `''` gelijkmatig of `'late'` pas aan het eind, zie `krExpected()`; de verwachte voortgang van een outcome is het gemiddelde daarvan), `contribs` (`{id,owner,text}`; bestaat nog in de data maar wordt niet meer getoond), `checkins` (`{id,date,confidence,note,by}`), `parked` (true = op de parkeerplaats voor de volgende PI; `sortedOutcomes()` geeft alleen niet-geparkeerde outcomes, `parkedOutcomes()` de geparkeerde), `checks` (outcome-check: `{invloed,termijn,meetbaar,capaciteit,eerstestap}` als booleans; vragen in `OCHECK`; alleen inklapbaar in het zijpaneel, niet op het bord).
  - Kwaliteit (geen eigen kolom, berekend): `qualityChecks(o)` toetst de formulering met de regels uit de PI Outcome Generator (`OUTPUT_WORDS`, `isPlaceholderKr`), in twee groepen: `inhoud` (is het een outcome: geen output-woorden, 2-5 key results die resultaat meten, echte start en doel, een voorlopend key result) en `compleet` (OGSM-doel, eigenaar); de titel mag kort blijven, een "zodat" is niet nodig. Score via `qualityBadge`, lijst met tips via `qualityList` in het zijpaneel (`#oqual`), overzicht van alle outcomes via de knop Kwaliteit (`renderQuality`, `#qcRoot`). Uitleg over een goede outcome in `guideHtml()`, met link naar de generator (`GENERATOR_URL`). Los daarvan de handmatige haalbaarheidscheck `OCHECK`.
  - `milestones`: `row_ref` (een outcome-id; `art` is een oude, niet meer getoonde rij LACE-ritme), `contrib_ref` (oude bijdrage-koppeling, niet meer getoond; nieuwe mijlpalen krijgen `''`), `iter` (kolomindex), `type` (`fixed`/`learn`/`sync`/`release`), `status` (`planned`/`done`/`risk`/`missed`), `learning`, `decision`, `depends_on` (lijst met mijlpaal-id's; getekend als lijnen door `drawDeps()` in een SVG-laag over het bord, rood gestippeld als de voorganger later staat of gemist is).
  - `milestones.committed` (migratie 016): `false` = uncommitted, getekend met een gestippelde rand en label (`.callout.uncommitted`); aan/uit via het vinkje in het zijpaneel (`#m-unc`).
  - `tasks` (planner): `title`, `outcome_ref` (`''` = Run & overig), `milestone_ref`, `owner`, `status` (`todo`/`doing`/`waiting`/`done`), `iter` (null = geen), `checklist` (`{id,text,done}`), `notes`, `sort_order`. Wordt apart geladen (`loadTasks`) met een eigen realtime-kanaal; ontbreekt de tabel, dan toont de Planner een melding en werkt de rest gewoon.
  - `ogsm`: OGSM van het LACE-team. Eén rij `id = 'objective'` (`kind = 'objective'`, de ambitie) en rijen met `kind = 'goal'` (`code`, `title`, `strategy`, `measure`, `color` 1-6, `sort_order`). Daarnaast rijen met `kind = 'cio'` voor CIO Office-doelen (tweede kolom; `measure` dient als toelichting). Outcomes verwijzen met `ogsm_ref` (hoofddoel), `ogsm_extra` (extra doelen) en `cio_ref` (CIO Office-doel). Het bord nest per OGSM-groep subgroepen per CIO Office-doel (`cioGroups`, `.cgroup`). Het bord groepeert outcomes per doel in een linkerkolom (`ogsmGroups`), met lijnen in `drawDeps()`. Wordt apart geladen (`loadOgsm`); ontbreekt de tabel, dan werkt de rest gewoon.
  - `decisions` (Management Review-bord, migratie 014): `kind` (`needed`/`risk`/`confirmed`/`action` = Decisions Needed, Risks, Decisions Confirmed, Actions), `title`, `notes`, `owner`, `due` (datum of null), `outcome_ref` (optioneel), `sort_order`. Knop 'Review' boven het bord opent een paneel (`renderReview`, `#rvRoot`); briefjes slepen met native drag-and-drop. Open items (niet `confirmed`) met een outcome tonen labels op die outcome (`reviewTags`). Wordt apart geladen (`loadDecisions`).
  - `absences` (migratie 015, vult ook feestdagen en schoolvakanties regio Midden 2026-2027): `kind` (`vakantie`/`afwezig`/`feestdag`/`schoolvakantie`), `name`, `start_date`, `end_date` (in de app `startDate`/`endDate`). Rij 'Vakanties' onder de iteratiekoppen (`absRow`): balkjes per persoon, schoolvakanties als band, feestdagen als arcering over het hele bord (`#calLines` in `drawDeps()`); teller 'x afwezig' per iteratie (`awayIn`). Knop 'Vakanties' opent een paneel (`renderAbsPanel`, `#abRoot`). Wordt apart geladen (`loadAbsences`).
  - `settings`: één rij `id = 'pi'` met startdatum, iteratielengte, aantal iteraties, IP-iteratie, naam, `next_pi_name` (naam van de PI van de parkeerplaats).
- In `app.js` heten velden camelCase; `KEYMAP` vertaalt naar de snake_case-kolommen (`toRow`/`fromRow`). Nieuwe kolom met een andere naam? Voeg hem toe aan `KEYMAP`.
- Schrijven gaat via `queue(col, id, patch, delay)` (optimistisch lokaal bijwerken, daarna debounced `update`). Realtime-events en `loadAll()` leggen openstaande wijzigingen eroverheen (`overlay`), zodat typen niet wordt overschreven.
- Drie weergaven via tabs en de URL-hash: Outcome Board (standaard), `#planner` en `#sync`. `renderViews()` tekent de actieve weergave; gebruik die in plaats van `renderBoard()` na een wijziging.
- Doelen (migratie 012) en outcomes (migratie 013) hebben een `owner`, rechtsboven in de cel als voornaam (`ownerChip`). Lijnen zijn per lijn licht verschillend via `seeded(id)`: speels maar stabiel bij hertekenen.
- Exporteren (knop Exporteren): `boardImage()` maakt met `html-to-image@1.11.13` (pas bij klikken geladen van jsDelivr) een PNG van `#viewBoard`; `body.exporting` verbergt knoppen en de parkeerplaats. PDF = die afbeelding afdrukken via een verborgen iframe (Opslaan als PDF).
- Vaste kolommen: `.boardbox` scrolt zelf (max. schermhoogte); OGSM-, CIO- en outcome-kolom zijn `position:sticky` met vaste breedtes (`--ogw`, `--ciow`, `--ocolw`), de kop (`.ogroup.head`) blijft bovenaan. OGSM-lijnen staan in een eigen SVG-laag boven de vaste kolommen (`svg.oglayer`) en worden bij scrollen opnieuw getekend.
- Werkbalk boven het bord: zichtbaar alleen Review en Exporteren; Vakanties, Kwaliteit, Afhankelijkheden en Alles uitklappen staan in het menu Meer (`#moreMenu`). Ingeklapte outcomes tonen alleen titel, status (met % in de tooltip) en eigenaar; bij laden is alles ingeklapt (`focusId` geeft standaard null), key results zie je pas na openklappen.
- Weergave: `renderBoard()` bouwt het bord als HTML-string; het zijpaneel (`buildDrawer`/`syncDrawer`) wordt apart bijgewerkt zodat focus en cursor behouden blijven.

## Afspraken
- **Alle tekst in de interface is Nederlands**, kort en concreet. Termen uit SAFe (PI, ART, IP-iteratie, Inspect & Adapt, business value, predictability) blijven zoals ze zijn.
- **Kleuren alleen via de tokens** bovenaan `styles.css`, met waarden voor licht én donker thema (drie blokken: `:root`, `prefers-color-scheme: dark`, `[data-theme="dark"]`). Geen losse hex-waarden in componenten.
- Escapen: alle gebruikersdata die in HTML terechtkomt gaat door `esc()`.
- Toegankelijk: echte `<button>`s, `aria-label` op icoonknoppen, klikdoelen ±44px waar het kan.
- Klassenamen controleren op botsingen (eerder brak `.ghost` de knoppen `.btn.ghost`).

## Databasewijzigingen
1. Maak een nieuw, genummerd bestand in `supabase/migrations/` (bijv. `005_….sql`) met `add column if not exists` e.d., zodat het veilig opnieuw kan draaien.
2. Werk ook `supabase/schema.sql` bij, zodat een nieuwe installatie meteen goed is.
3. Voeg in `check()` in `app.js` een herkenbare foutmelding toe die naar de migratie verwijst.
4. **De migratie moet in Supabase gedraaid zijn vóór de code op `main` komt**, anders krijgt het hele team foutmeldingen bij opslaan. Zet dit expliciet in de pull request.

## Testen
- Open `index.html?demo` (lokaal of op de live site): Supabase wordt dan vervangen door voorbeelddata in het geheugen (`test/demo-data.js`). Niets wordt opgeslagen. Breid de demodata uit als je nieuwe velden toevoegt.
- `node test/smoke.js` draait een snelle browsertest in demomodus (laden, outcome bewerken, check-in, outcome toevoegen, slepen, geen JS-fouten). `--shot` maakt `test/screenshot.png`. Vereist Playwright (`npm i -D playwright && npx playwright install chromium`).
- Draai minimaal `node --check app.js` en de smoke-test vóór je een pull request maakt, en voeg een check toe aan `test/smoke.js` voor nieuwe functies.

## Werkwijze
- Werk op een eigen branch en open een pull request naar `main`; push niet direct naar `main`.
- Commitberichten en PR-beschrijvingen in het Nederlands.

## Versie en cache
GitHub Pages cachet bestanden tot ±10 minuten. `index.html` laadt `styles.css`, `config.js` en `app.js` met `?v=<versie>`; verhoog die versie (ook in de tekst `Versie …` onder het bord) bij elke wijziging die live gaat, zodat browsers direct de nieuwe bestanden ophalen.

## Inhoud laden
Eenmalige inhoud (zoals de ideeën voor PI 27.1) staat in `supabase/seeds/`. Zo'n script vult alleen lege velden aan, maakt geen dubbelingen en kan veilig opnieuw draaien. Mijlpalen van geparkeerde outcomes tellen niet mee in de voortgang.
