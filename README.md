# DNLS Sprintbord

Intern sprintbord voor het team: taken per sprint, eigenaar en status, een agenda met de momenten met de klant, en een assistent planner die de planning aanpast op basis van een bericht.

**Link:** https://cschoorl.github.io/dnls-planning-intern-sprints-/

De pagina is één statisch bestand (`index.html`) op GitHub Pages. Alle gegevens staan in Supabase, achter inloggen. In deze repository staat geen planning, geen taak en geen klantinformatie.

## Hoe het in elkaar zit

| Onderdeel | Waar | Wat |
|---|---|---|
| Pagina | `index.html` | Bord, agenda, taakvenster en chat. Geen build-stap. |
| Koppeling | `config.js` | Supabase-URL en de publieke sleutel. |
| Database | `supabase/schema.sql` | Tabellen `members`, `sprints`, `events`, `tasks`, toegangsregels en realtime. |
| Assistent | `supabase/functions/planner/` | Edge Function die Claude aanroept. De API-sleutel staat alleen daar. |
| Startgegevens | `private/seed.sql` | Niet in git. Staat lokaal bij Caesar. |

Toegang werkt in twee lagen. Je moet ingelogd zijn, en je e-mailadres moet in de tabel `members` staan. Wie niet in die tabel staat, ziet niets, ook niet met een geldig account.

## Eenmalig instellen

1. **Schema.** Open het Supabase-project, ga naar SQL Editor en draai `supabase/schema.sql`.
2. **Startgegevens.** Vul in `private/seed.sql` de e-mailadressen van het team in en draai het bestand in de SQL Editor. Daarmee staan de sprints, de momenten en alle taken erin.
3. **Accounts.** Ga naar Authentication > Users en maak per teamlid een gebruiker aan met hetzelfde e-mailadres als in stap 2, met een wachtwoord. Zet daarna onder Authentication > Sign In / Providers het aanmelden van nieuwe gebruikers uit.
4. **Koppelen.** Zet in `config.js` de Project URL en de anon (publishable) key uit Project Settings > API. Commit en push. Na een minuut werkt de link hierboven.
5. **Assistent planner (optioneel).** Dit kost API-tegoed bij Anthropic.

   ```sh
   supabase login
   supabase link --project-ref <project-ref>
   supabase secrets set ANTHROPIC_API_KEY=<sleutel>
   supabase functions deploy planner
   ```

   Zet daarna `assistant: true` in `config.js` en push.

## Dagelijks gebruik

- **Taak toewijzen:** klik op "+ Toewijzen" op een kaart en kies een naam.
- **Status wijzigen:** sleep een kaart naar een andere kolom, of open de taak.
- **Sprint aanpassen:** "Sprint bewerken" rechtsboven de sprinttitel.
- **Assistent planner:** knop rechtsonder. Beschrijf wat er verandert; de wijzigingen worden toegepast en zijn per antwoord terug te draaien.

Een teamlid toevoegen: een rij in `members` (e-mailadres, korte id, naam) en een gebruiker onder Authentication.

## Lokaal draaien

```sh
python3 -m http.server 8000
```

Open daarna http://localhost:8000. De pagina praat met dezelfde Supabase-database als de live versie.

## Wat niet in git hoort

- De map `private/` (startgegevens en de oude artifact-versie).
- De `service_role` key van Supabase en de Anthropic API-sleutel. De anon key in `config.js` mag wel publiek zijn; de gegevens zijn afgeschermd met row level security.
