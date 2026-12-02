# Nytt der du bur – regler for kodeagenter

Les `docs/VISJON.md` og oppdraget du har fått (`docs/oppdrag/NNN-navn/spec.md`) før du gjør noe.

## Kommandoer

- Før PR: kjør `.\check.ps1` (syntaks i egen JS, lokale lenker i HTML, vendor/ og nøkkelfiler) og ta resultatlinja med i PR-teksten. Mal: `D:\Repo\prosjektmal\oppsett\check_mal.ps1`.
- (fylles inn: start, test, bygg)

## Arbeidsflyt

1. Ett oppdrag om gangen. Ideer utenfor oppdraget skrives i `docs/IDEBANK.md`.
2. Kjør akseptkriteriene og AGY-kontrollen før «klar for test».
3. **Commit og push (V47):** Gren `git switch -c claude/<KODE>-<nr>`. Commit når `check.ps1` er grønn og AGY-funnene er avgjort. Push bare til egen gren `claude/<KODE>-<nr>` med `git push -u origin claude/<KODE>-<nr>`, og lag PR (som utkast med `gh pr create --draft` til kontrollen er ferdig). Aldri push til `main`.
4. **Sammenslåing (V47):** Økta slår sammen PR-en når Oleiv har testet og sagt ja, og rydder grenen og arbeidskopien på PC-en etterpå. Aldri `git reset --hard` eller `git clean`.
5. **Økta kjører selv (L6b):** Økta kjører akseptkriterier, tester og egne kommandoer selv i Auto. Den gir Oleiv kommandoer å kjøre bare når noe krever administrator, sletter filer eller skriver utenfor repoet og avtalte mapper.

## Verktøy

- **Playwright** (MCP): visuell nettleser- og konsollsjekk av HTML og UI før «klar for test».
- **context7** (MCP): slå opp fersk bibliotekdokumentasjon før implementering.
- **frontend-design** (plugin): ved utforming og større oppgradering av grensesnitt og visninger.

## Lenker

- GitHub: https://github.com/kvesstdesign/nytt-der-du-bur
- Drive: (APP_ROT)/Nytt der du bur
