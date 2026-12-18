# CallRack

Domácí „homebrew" repozitář aplikací pro **Commodore Callback 8020** (Sailfish OS).
Inspirováno [webos-internals/preware](https://github.com/webos-internals/preware).

Repo drží zdrojáky vlastních aplikací, staví z nich RPM, umí zařadit i RPM cizích
aplikací z odkazů, a všechno publikuje jako **feed** (katalog + RPM repozitář) na
GitHub Pages. Klient **CallRack** (appka na telefonu) feed prochází.

## Formát / kompatibilita s Commodore App Store
Commodore App Store = **Jolla store‑client nad zypper repem** (`store-repository.jolla.com/f671`).
CallRack používá **stejné konvence**: standardní harbour RPM (prefix `harbour-`, ikony
86/108/128/172, `X-Nemo-Application-Type=silica-qt5`), feed je zároveň **zypper repo**
(`createrepo_c` → `repodata/`), a instalace jde přes **PackageKit** jako u Jolla store.
Appky z CallRacku se tak chovají a instalují stejně jako z obchodu Commodore.

## Struktura
```
apps/<název>/            zdrojáky vlastních aplikací (čisté QML)
catalog/apps.yaml        metadata aplikací (název, kategorie, popis, screenshoty, build)
external-sources.yaml    odkazy na RPM cizích aplikací (zrcadlí se do repa)
screenshots/             screenshoty (soubory zmíněné v apps.yaml)
tools/                   build_apps.py, fetch_external.py, build_catalog.py
.github/workflows/       CI (build + publikace na GitHub Pages)
build/public/            (generuje CI) feed: catalog.json + rpms/ + repodata/ + icons/
```

## Jak to funguje (CI)
Při pushi do `main` GitHub Actions:
1. **postaví vlastní appky** (`tools/build_apps.py`) – čisté QML → noarch RPM (bez SDK),
2. **stáhne cizí RPM** podle `external-sources.yaml`,
3. **sestaví feed** (`tools/build_catalog.py`) → `catalog.json` + kopie RPM/ikon/screenshotů,
4. **vygeneruje repo metadata** (`createrepo_c`) → feed je i plnohodnotný zypper repo,
5. **publikuje** na GitHub Pages.

Feed je pak na `https://<user>.github.io/CallRack/` (catalog.json, rpms/, repodata/).

### Jednorázové nastavení
GitHub → **Settings → Pages → Source: GitHub Actions**.

## Přidání vlastní aplikace
1. Zdrojáky do `apps/harbour-mojeapp/` (layout jako ostatní: `qml/`, `harbour-mojeapp.desktop`, `icons/<velikost>/harbour-mojeapp.png`).
2. Záznam do `catalog/apps.yaml`:
   ```yaml
   harbour-mojeapp:
     title: Moje Appka
     category: Utilities
     summary: Krátký popis
     description: Delší popis…
     author: 72ka
     screenshots: [mojeapp-1.png]     # soubory dej do screenshots/
     build:
       type: noarch-qml
       version: "1.0"
       requires: [sailfishsilica-qt5]
   ```
3. Push → CI appku postaví a zařadí.

> Appky s C++ (kompilované) tenhle jednoduchý noarch pipeline nestaví – ty je potřeba
> postavit v Sailfish SDK a jejich RPM přidat jako „cizí" přes `external-sources.yaml`.

## Přidání cizí aplikace
1. Do `external-sources.yaml`:
   ```yaml
   sources:
     - name: harbour-neco
       url: https://.../harbour-neco-1.0-1.aarch64.rpm
   ```
2. Metadata (kategorie, popis, screenshoty) do `catalog/apps.yaml` pod klíčem `harbour-neco` (bez sekce `build`).
3. Push → CI RPM stáhne a zařadí.

## Instalace aplikací na telefonu (bez rootu)
Jednorázově v telefonu povol **neověřené zdroje** (instalace cizích RPM). Pak:
- buď použij appku **CallRack** – u aplikace ťukni **Instalovat / Aktualizovat / Odebrat**
  (appka si RPM stáhne z feedu a nainstaluje přes PackageKit, žádný root ani přidávání repa),
- nebo RPM stáhni ručně z feedu (`…/rpms/<soubor>.rpm`) a otevři/ťukni na něj.

> Volitelně (pro pokročilé, vyžaduje root/dev‑mode) jde feed přidat i jako zypper repo:
> `ssu ar callrack https://72ka.github.io/CallRack/ ; pkcon refresh` a pak `pkcon install …`.

## Klient CallRack (appka)
`apps/harbour-callrack` – prochází katalog (kategorie → seznam → detail s popisem,
screenshotem, verzí, autorem) a **instaluje / aktualizuje / odebírá jedním ťuknutím**
přes PackageKit.

One‑tap instalace je v **C++** (`src/packagekit.*`, QtDBus → `org.freedesktop.PackageKit`),
protože PackageKit přes čisté QML nejde (D‑Bus signály mají velká písmena). Klient je
proto **kompilovaná aarch64 appka**.

**Staví se automaticky v CI** v Sailfish SDK kontejneru (job `build-client`, image
`coderus/sailfishos-platform-sdk`, `mb2 build`) a výsledný RPM se zařadí do feedu.
Ruční build v SDK tedy netřeba; případně jde RPM dát do `prebuilt/` ručně.

> **Pozor na verzi SDK:** ve `.github/workflows/build.yml` musí `env.SFOS_RELEASE`
> a tag u `container.image` být **stejná hodnota** a musí existovat na Docker Hubu
> (coderus/sailfishos-platform-sdk/tags). Default `4.6.0.15`. Build Qt5/sailfishapp
> appky z 4.6 obvykle běží i na 5.3.0, ale **ověř na zařízení**; když je dostupný
> 5.x image, nastav ho.

Klient si RPM **stáhne z feedu sám** a nainstaluje přes PackageKit `InstallFiles`
(stejné jako ťuknout na stažené RPM) — **bez rootu a bez přidávání repa**. Na telefonu
musí být povolené **neověřené zdroje**. (Odebrání = `RemovePackages` podle package‑id.)

## Lokální build (bez CI)
```sh
python3 tools/build_apps.py --out build/rpms
python3 tools/fetch_external.py --out build/rpms
python3 tools/build_catalog.py --rpms build/rpms --out build/public
createrepo_c build/public
```
Vyžaduje `rpm`, `createrepo-c`, `python3-yaml` (a `cpio` na ikony cizích appek).
