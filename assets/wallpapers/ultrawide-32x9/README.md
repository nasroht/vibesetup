# Ultrawide 32:9 Wallpapers (`5120×1440`)

Curated `5120×1440` (`32:9`) bespoke and locally rendered `FLUX.2-klein-4B` wallpapers tracked via **Git LFS** for Samsung 49" OLED (`100%` scale, dark outer margins around a centered `3440×1440` Niri-style solo column).

## Tracked Wallpapers (12 PNGs via Git LFS)

| File | Theme / Description | Pipeline |
| :--- | :--- | :--- |
| `02_catppuccin_lofi_loft.png` | Catppuccin Mocha Lo-Fi Attic Loft | Bespoke `1376×768` centered & feathered (`#11111b` wings) → `5120×1440` |
| `03_catppuccin_lofi_girl.png` | Catppuccin Mocha Lo-Fi Window Study | Local `FLUX.2-klein-4B` + `RealESRGAN_x4plus` (`7680×4288`) feathered (`#000000` wings) → `5120×1440` |
| `05_catppuccin_lofi_rain_study.png` | Catppuccin Mocha Rainy Conservatory Study | Bespoke `1376×768` centered & feathered (`#0e0f18` wings) → `5120×1440` |
| `06_catppuccin_manga_rain_alley.png` | Rain-Slicked Seinen Manga Alley | Bespoke borderless `32:9` panoramic crop (`1376×387`) → `5120×1440` |
| `08_catppuccin_manga_moon_shrine.png` | Crescent Moon Mountain Shrine Steps | Bespoke `1376×768` centered & feathered (`#0b0c13` wings) → `5120×1440` |
| `09_flux32x9_writer_coffee_dog.png` | Window-Seat Writer, Coffee & Golden Retrievers | Native `32:9` local `FLUX.2-klein-4B` (`2048×576`) → `8192×2304` → `5120×1440` |
| `10_flux32x9_kissaten_coffee_gecko.png` | Late-Night Kissaten Coffee Bar & Terrarium Gecko | Native `32:9` local `FLUX.2-klein-4B` (`2048×576`) → `8192×2304` → `5120×1440` |
| `11_flux32x9_rainy_loft_desk_gecko.png` | Rainy Loft Desk, Pour-Over Coffee & Gecko | Native `32:9` local `FLUX.2-klein-4B` (`2048×576`) → `8192×2304` → `5120×1440` |
| `12_flux32x9_coffee_bar_shiba.png` | Twilight Coffee-Bar Window Nook with Shiba Inu | Native `32:9` local `FLUX.2-klein-4B` (`2048×576`) → `8192×2304` → `5120×1440` |
| `13_flux32x9_nordic_fjord_cabin_coffee.png` | Nordic Timber Fjord Cabin, Stove, Coffee & Retrievers | Native `32:9` local `FLUX.2-klein-4B` (`2048×576`) → `8192×2304` → `5120×1440` |
| `14_flux32x9_nordic_snow_study_fireplace.png` | Nordic Snow Study, Hi-Fi, Aurora & Fireplace | Native `32:9` local `FLUX.2-klein-4B` (`2048×576`) → `8192×2304` → `5120×1440` |
| `15_flux32x9_nordic_lake_pier_bluehour.png` | Blue-Hour Scandinavian Lake Pier, Lantern & Husky | Native `32:9` local `FLUX.2-klein-4B` (`2048×576`) → `8192×2304` → `5120×1440` |

## Companion Wallhaven Picks (Not Stored in Git)

If you want the 3 third-party Wallhaven wallpapers that complete the 15-image rotation (`01`, `04`, `07`), download them directly:

- `01` — Twilight Spires & Sunset Mist (`5120×1440`): https://wallhaven.cc/w/wyjzm7
- `04` — Midnight Snow Station by Cornelius Dammrich (`5920×1665`): https://wallhaven.cc/w/k8dmwm
- `07` — Moonlit Harbor by Johan Christian Dahl (`5120×1440`): https://wallhaven.cc/w/p8dj3p

## Usage

- **Slideshow folder:** Copy these PNGs (plus any manual picks above) into `C:\Users\nasroht\Pictures\Wallpapers\Ultrawide-32x9` and select it under Windows 11 Desktop Slideshow (`Fill`, 15-minute shuffled rotation).
- **Generate more locally:** Invoke `vibe-img.ps1 -Mode wallpaper -Ratio 32:9 -Prompt "..."` on `miniwin`.
