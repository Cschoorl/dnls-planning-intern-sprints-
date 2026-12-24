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
| Pagina | `index.html` | Bord, agenda, userflows, beheer van het klantportaal, taakvenster en chat. Geen build-stap. |
| Koppeling | `config.js` | Supabase-URL en de publieke sleutel. |
| Klantportaal | `portal.html` | Het sprintbord voor DNLS, alleen lezen, met een eigen toegangscode per persoon. Bevat zelf geen gegevens. |
| Beheer portaal | `index.html`, weergave Beheer | Voor het team: wie toegang heeft, berichten en vragen, en de feedback van DNLS. `portal-beheer.html` stuurt alleen nog door. |
| Database portaal | `supabase/portal.sql` | Tabellen `portal_codes`, `portal_posts`, `portal_feedback` en de functies waarmee DNLS leest en feedback stuurt. |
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

Op `portal.html` ziet DNLS het sprintbord zoals het team het ziet: de sprints die open staan, met uitleg, voortgang en de taken per status. Alleen om te lezen. Er is een extra pagina "Berichten en feedback", waar DNLS op vragen reageert en feedback stuurt. Taken in het spoor "Nodig van DNLS" staan daar ook, per sprint, en niet op het bord of in de voortgang van het portaal. Op ons eigen bord blijven ze gewoon staan. De agenda staat er niet in; per open sprint zien ze wel de momenten van die sprint.

**Sprints op slot.** Van een sprint die nog niet open staat, ziet DNLS alleen naam, titel en datums. Het team zet een sprint open onder "Beheer" > "Sprints voor DNLS"; er gaat niets vanzelf open.

**Wat DNLS niet ziet:** wie een taak doet, notities, de tekst van onderdelen (wel hoeveel er klaar zijn), userflows en taken die op "Intern" staan. De database bepaalt dat in de functie `portal_data()`; de pagina krijgt die gegevens nooit binnen. Verder is alles in een open sprint meteen zichtbaar, ook nieuwe taken en gewijzigde titels.

- **Een taak verbergen:** open de taak op het bord en vink "Intern" aan. Op ons bord krijgt de kaart het label "Intern".
- **Uitleg vooraf:** vul bij "Sprint bewerken" in wat er in de sprint gebeurt. Dat staat bovenaan die sprint in het portaal.
- **Terugblik na een sprint:** klik op het bord op "Sprint bewerken" en vul "Wat hebben we gebouwd" en "Waar willen we feedback op" in. Dat staat dan bovenaan die sprint in het portaal. Leeg is niet zichtbaar.
- **Meekijken:** `portal.html#voorbeeld` toont precies wat DNLS ziet, in een browser waar het bord al open is geweest.

**Toegang.** Geen accounts en geen wachtwoorden. Iedereen bij DNLS krijgt een eigen link met een persoonlijke code erin (`portal.html#code=…`). De browser onthoudt de code; hij verdwijnt uit de adresbalk. Deze code is een andere dan de teamcode en geeft alleen toegang tot het portaal. Geef DNLS dus nooit de teamcode.

- **Iemand toegang geven:** open op het bord "Beheer", vul bij "Toegang voor DNLS" een naam in en klik op "Link maken". Kopieer de link direct en stuur hem persoonlijk door: de database bewaart alleen een hash, dus de link is daarna niet meer op te vragen.
- **Link kwijt of uitgelekt:** klik bij die naam op "Intrekken" en maak een nieuwe. Eerdere feedback van die persoon blijft staan.

**Beheren** via "Beheer" in het sprintbord, onder Userflows: links maken en intrekken, vragen, berichten en documenten klaarzetten, en feedback lezen. Reacties op een vraag ziet iedereen bij DNLS onder die vraag terug; algemene feedback ziet alleen het team.

**Inrichten:** draai `supabase/portal.sql` in Supabase > SQL Editor, in het project van het sprintbord. Het script is herhaalbaar. Draai het vóór een nieuwe versie van de pagina's online gaat.

Het voorbeeld `portal-voorbeeld.html` bevat alleen verzonnen teksten, geen gegevens uit de planning. Het vraagt om een demo-code (`dnls-voorbeeld`); die staat in de broncode en beschermt niets.

## Lokaal draaien

```sh
python3 -m http.server 8000
```

Open daarna http://localhost:8000. De pagina praat met dezelfde Supabase-database als de live versie.

## Wat niet in git hoort

- De map `private/` (startgegevens, de teamcode en de oude artifact-versie).
- De `service_role` key van Supabase en de Anthropic API-sleutel. De anon key in `config.js` mag wel publiek zijn; de gegevens zijn afgeschermd met row level security.
