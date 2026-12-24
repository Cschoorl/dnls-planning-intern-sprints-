# DNLS Sprintbord

Intern sprintbord voor het team: taken per sprint, eigenaar en status, een agenda met de momenten met de klant, en een assistent planner die de planning aanpast op basis van een bericht.

**Link:** https://cschoorl.github.io/dnls-planning-intern-sprints-/

De pagina is één statisch bestand (`index.html`) op GitHub Pages. Alle gegevens staan in Supabase, achter een gedeelde teamcode. In deze repository staan geen planning en geen taken. De eerste versie van de userflows staat er wel in (`flows.json`).

## Toegang

Er zijn geen accounts. Het team gebruikt één gedeelde teamcode; DNLS krijgt per persoon een eigen code voor het portaal (zie Klantportaal). Iedereen vult één keer per apparaat dezelfde teamcode in; daarna onthoudt de browser hem. Zonder de juiste code geeft de database niets terug en neemt hij niets aan.

- **Delen:** stuur een collega de link met `#code=<teamcode>` erachter. De code wordt dan vanzelf ingevuld en verdwijnt uit de adresbalk. Deel zo'n link alleen met het team: wie de code heeft, kan alles lezen en wijzigen.
- **Code wijzigen** (bijvoorbeeld als hij is uitgelekt): draai dit in Supabase > SQL Editor. Iedereen moet daarna de nieuwe code invullen.

  ```sql
  update public.access
  set code_hash = encode(sha256(convert_to('NIEUWE-LANGE-CODE', 'UTF8')), 'hex');
  ```

  Kies een lange, willekeurige code. Er zit geen rem op het aantal pogingen, dus een korte code is te raden.
- **Uitloggen** rechtsboven wist de code op dat apparaat.

## Hoe het in elkaar zit

| Onderdeel | Waar | Wat |
|---|---|---|
| Pagina | `index.html` | Bord, agenda, userflows, taakvenster en chat. Geen build-stap. |
| Koppeling | `config.js` | Supabase-URL en de publieke sleutel. |
| Klantportaal | `portal.html` | Pagina voor DNLS, met een eigen toegangscode per persoon. Bevat zelf geen gegevens. Los van het bord. |
| Beheer portaal | `portal-beheer.html` | Voor het team, met de teamcode: wat DNLS ziet, wie toegang heeft, en de feedback van DNLS. |
| Database portaal | `supabase/portal.sql` | Tabellen `portal_codes`, `portal_items`, `portal_posts`, `portal_feedback` en de functies waarmee DNLS leest en feedback stuurt. |
| Database | `supabase/schema.sql` | Tabellen `team`, `sprints`, `events`, `tasks`, `access` en de toegangsregels. |
| Assistent | `supabase/functions/planner/` | Edge Function die Claude aanroept. De API-sleutel staat alleen daar. |
| Startgegevens | `private/` | Niet in git. Staat lokaal bij Caesar, samen met de teamcode. |

De pagina stuurt de teamcode bij elk verzoek mee als header `x-team-code`. De database vergelijkt de hash ervan met de tabel `access` (functie `has_access()`), en elke tabel laat alleen rijen door als dat klopt. Wijzigingen van anderen komen binnen via een seintje over Supabase Realtime, waarna de pagina de tabel opnieuw ophaalt.

## Opnieuw opzetten

De live database is al ingericht. Voor een nieuw Supabase-project:

1. Draai `private/setup.sql` in de SQL Editor. Dat bevat het schema, de teamcode en alle gegevens. Zonder dat bestand: draai `supabase/schema.sql` en stel daarna een code in met het voorbeeld onderaan dat bestand.
2. Zet in `config.js` de Project URL en de publishable key. Commit en push.

## Assistent planner aanzetten (optioneel)

Dit kost API-tegoed bij Anthropic.

```sh
npx supabase link --project-ref <project-ref>
npx supabase secrets set ANTHROPIC_API_KEY=<sleutel>
npx supabase functions deploy planner --no-verify-jwt
```

Zet daarna `assistant: true` in `config.js` en push. De functie controleert zelf de teamcode, daarom staat de JWT-controle uit.

## Dagelijks gebruik

- **Taak toewijzen:** klik op "+ Toewijzen" op een kaart en vink één of meer namen aan. Het menu blijft open tot je op "Klaar" of ernaast klikt. Het filter bovenaan toont een gedeelde taak bij iedereen die erop staat.
- **Status wijzigen:** sleep een kaart naar een andere kolom, of open de taak.
- **Sprint aanpassen:** "Sprint bewerken" rechtsboven de sprinttitel.
- **Assistent planner:** knop rechtsonder. Beschrijf wat er verandert; de wijzigingen worden toegepast en zijn per antwoord terug te draaien.

Een naam toevoegen aan het toewijsmenu: een rij in de tabel `team` (korte id, naam, volgorde).

## Userflows

Het tabblad Userflows is een vrij bord, met een eigen bord voor gebruikers, website, adverteerdersportaal, CRM, CMS, de aanvraag en open vragen.

- **Verplaatsen:** sleep een blok. Sleep een vak aan de titel, dan gaat de inhoud mee.
- **Typen:** dubbelklik op een blok, tekst, titel of pijl. Dubbelklik op een lege plek voor een nieuw blok.
- **Pijl:** selecteer een blok en sleep vanaf een oranje punt naar een ander blok. Laat je los op een lege plek, dan komt daar een nieuw blok.
- **Bord verschuiven:** scrol, of sleep met de spatiebalk ingedrukt. Zoomen: Ctrl of Cmd met scrollen, of knijpen.
- **Meer blokken kiezen:** sleep een kader, of klik met Shift. Ook kopiëren, plakken, dupliceren, verwijderen en ongedaan maken werken met de bekende toetsen.

De beginversie staat in `flows.json`. Alles wat iemand aanpast, staat als eigen rij in de tabel `tasks` met `sprint = '_canvas'` en gaat voor op `flows.json`. Die rijen verschijnen niet tussen de taken. Er is geen extra tabel nodig.

## Klantportaal

Op `portal.html` ziet DNLS de stand van zaken: de lopende sprint, wat we van DNLS nodig hebben, de afspraken, berichten en links. DNLS kan lezen, op vragen reageren en feedback sturen, meer niet.

**Toegang.** Geen accounts en geen wachtwoorden. Iedereen bij DNLS krijgt een eigen link met een persoonlijke code erin (`portal.html#code=…`). De browser onthoudt de code; hij verdwijnt uit de adresbalk. Deze code is een andere dan de teamcode en geeft alleen toegang tot het portaal. Geef DNLS dus nooit de teamcode.

- **Iemand toegang geven:** open `portal-beheer.html`, vul bij "Toegang voor DNLS" een naam in en klik op "Link maken". Kopieer de link direct en stuur hem persoonlijk door: de database bewaart alleen een hash, dus de link is daarna niet meer op te vragen.
- **Link kwijt of uitgelekt:** klik bij die naam op "Intrekken" en maak een nieuwe. Eerdere feedback van die persoon blijft staan.

**Wat zichtbaar is.** Niets, tot het team het aanvinkt in het beheer (een rij in `portal_items` met `shown = true`). Titel en toelichting voor DNLS staan in die tabel en zijn los van het bord. Status en datums van taken en sprints komen wel uit het bord. Eigenaren, notities, onderdelen en userflows zijn nooit zichtbaar. `portal.html#voorbeeld` toont precies wat DNLS ziet, met de teamcode van het bord in dezelfde browser.

**Afscherming.** Een portaalcode geeft geen rechten op de tabellen. De pagina leest alleen via de functie `portal_overview()`, die in de database bepaalt wat eruit komt.

**Eenmalig inrichten:** draai `supabase/portal.sql` in Supabase > SQL Editor. Zonder die stap meldt het portaal dat het niet bereikbaar is.

Het voorbeeld `portal-voorbeeld.html` bevat alleen neutrale teksten, geen gegevens uit de planning. Het vraagt om een demo-code (`dnls-voorbeeld`); die staat in de broncode en beschermt niets.

**Beheren** via `portal-beheer.html`. Die pagina vraagt de teamcode van het bord en laat je:

- kiezen welke sprints, taken en momenten DNLS ziet, met een korte toelichting voor DNLS;
- links met een persoonlijke code maken en intrekken;
- vragen, berichten en links klaarzetten (direct zichtbaar of eerst als concept), met een datum waarvoor je antwoord graag wilt;
- feedback van DNLS lezen en als verwerkt markeren. Feedback komt in de tabel `portal_feedback` te staan. Reacties op een vraag ziet iedereen bij DNLS onder die vraag terug; algemene feedback ziet alleen het team.

Het beheer en de SQL hieronder doen hetzelfde. Gebruik de SQL alleen als de pagina niet werkt.

```sql
-- Een sprint zichtbaar maken, met de tekst voor DNLS
insert into public.portal_items (id, kind, ref, shown, title, note)
values ('sprint:sprint-1', 'sprint', 'sprint-1', true, 'Voorbeeldsprint', '')
on conflict (id) do update set shown = true, title = excluded.title, note = excluded.note;

-- Zet shown = false om het weer te verbergen
update public.portal_items set shown = false where id = 'task:TAAK-ID';
```

`kind` is `sprint`, `task` of `event`, en `ref` is het id uit de tabel waar het over gaat. Een taak is alleen zichtbaar als zijn sprint ook zichtbaar is.

## Lokaal draaien

```sh
python3 -m http.server 8000
```

Open daarna http://localhost:8000. De pagina praat met dezelfde Supabase-database als de live versie.

## Wat niet in git hoort

- De map `private/` (startgegevens, de teamcode en de oude artifact-versie).
- De `service_role` key van Supabase en de Anthropic API-sleutel. De anon key in `config.js` mag wel publiek zijn; de gegevens zijn afgeschermd met row level security.
