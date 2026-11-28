# 03 — Assets, artwork and colour scheme

All files were pulled from `base.apk` (`res/mipmap-*`, `res/drawable*`, `res/raw`, `assets/`) and
deduplicated to the **highest density** variant of each drawable.

Two hardware facts fall straight out of the artwork:

* `bike_default_img.png` shows the scooter branded **LEQISMART** — that is the OEM of the device
  family using this protocol.
* `default_car.png` is an **AVENTON Pace 500** e-bike rendering; the app is model-agnostic and this
  is just the "no photo yet" placeholder for e-bikes.

---

## 1. Scooter / vehicle artwork — `assets/scooter/`

| File | Size | What it is |
|---|---|---|
| `pic_scooter.png` | 300 KB, 1448×1086 | **Main scooter render** — dark grey deck with a cyan LED strip, red reflector accents, side profile, white background. This is the picture on the dashboard / login. |
| `pic.png` | 428 KB, 1520×1520 | Same scooter, square crop with more air above the handlebar (used where a taller frame is needed). |
| `default_car.png` | 652 KB, 1400×780 | White **AVENTON Pace 500** step-through e-bike, right-side profile. Placeholder for models without a user photo. |
| `bike_default_img.png` | 157 KB, 1000×1000 | Grey **LEQISMART** e-scooter, left-side profile — list-item thumbnail / default product image. |
| `car1.png` / `che_image.png` | 218 KB each | Identical copies of an older vehicle illustration used by the "bind scooter" screen. |
| `car_login_bg_icon.png` | 1.1 MB, 1276×2100 | Photograph of an empty mountain highway at dusk (login/onboarding background). |
| `img_car.png` | 27 KB | Small flat-style car/scooter glyph used in "no vehicle bound" cards. |
| `pic_moren.png` | 26 KB | "Default" (默認) placeholder image shown before the first render loads. |
| `icon_scooter.png`, `icon_scooter_white.png` | ~2 KB | 24 dp tab/map pins (dark and white variants). |

## 2. Branding — `assets/branding/`

| File | What it is |
|---|---|
| `logo_image.png` | "**Pro**" wordmark in blue with a cyan RSSI/hotspot fan — the app family logo (there is also a faded white "Bluetooth…" watermark in the same file). |
| `login_logo.png` | Logo used on the login screen (same mark on transparent background). |
| `launch_page.png` | Splash screen artwork (115 KB, xxxhdpi). |
| `bg.png` | Dark gradient background used by home/dialogs. |
| `ic_launcher.png` | Launcher icon (`@mipmap/ic_launcher`). |
| `image_register.png` | Illustration on the registration screen. |
| `mail_pic.png` / `pic_email.png` | "Check your e-mail" illustration for the register/forgot-password flow. |
| `pic_data.png` | Empty-state illustration for the statistics/records tab. |
| `xuanze1.png` | Selection check mark overlay for the vehicle picker. |

## 3. UI icons — `assets/ui-icons/`

| File | Meaning |
|---|---|
| `lanya.png` / `lanya_blue.png` | 藍牙 = Bluetooth, grey and blue (connected) states |
| `pic_home_bluetooth_n.png` / `_p.png` | Bluetooth tile on the home screen, normal / pressed |
| `chedeng_bg.png` | 車燈 = head-lamp button background |
| `chekuang_icon.png` / `chekuang_icon_blue.png` | "Vehicle frame" status icon, dark / active blue |
| `distance_1.png`, `distance_2.png` | Odometer / trip distance tiles |
| `icon_go_hint.png` | Big "GO" call-to-action used on the lock screen |
| `icon_light_round.png` | Ambient/mood light ring asset |
| `riding.png` | "Riding" state badge |
| `default_graph.png` | Empty chart placeholder |
| `choice.png` | Selected-vehicle tick |
| `pic_thedefault_120.png` | 120 px generic image placeholder |
| `user_header.png` | Default avatar |

## 4. Ride levels & medals — `assets/level-badges/`

`lv1.png … lv6.png` (colour) and `lv1_grey.png … lv6_grey.png` (locked) are the six rider levels;
`iocn_silvermedal.png`, `iocn_tree.png`, `vip.png` are the medal/VIP badges. All at xxxhdpi
(≈ 200–500 px), transparent PNG.

## 5. Fonts and media — `assets/fonts`, `assets/media`

| File | Notes |
|---|---|
| `BEBAS.TTF` | Bebas Neue — condensed display font used for the speed/odometer numerals in the dashboard UI (`assets/BEBAS.TTF` in the APK). |
| `login_background.mp4` (18 MB) | Looping video background of the login screen (`res/raw/login_video.mp4`). |
| `cactus.mp3` (440 KB) | Sound effect played when the vehicle alarm/find-my-scooter is triggered. |
| `camera_scan_beep.mp3` (1 KB) | QR-code scan beep. |
| `sample-user-manual.pdf`, `sample-user-manual-en.pdf` (1.9 MB each) | Official PDF manual bundled with the app (the two files are byte-identical: `sample.pdf` and `sample_en.pdf`; the app opens them through the in-app PDF viewer from `GET model/instruction`). |

---

## 6. Colour scheme

Extracted from `resources.arsc` → `extracted/res-values/colors.xml`
(app theme is `AppTheme` = `Theme.AppCompat.Light.NoActionBar`):

```
colorPrimary       #FF002060      ← brand navy (also colorAccent / colorPrimaryDark)
app_theme_color    → colorAccent → #FF002060
app_theme_sub_color→ #FF002060
app_theme_btn_text_color / main_color_FFFFFF → #FFFFFFFF
```

### 6.1 Brand colours

| Name | Hex | Where |
|---|---|---|
| **Primary navy** | `#002060` | buttons, tabs, selected state, dialogs right button |
| **Glow cyan** | `#00FFF1` | scooter deck LED, "GO" CTA, active highlights |
| Cyan light | `#3BFFFF` | gradients / arrows |
| Ice cyan | `#58E5FB` | charts, badges |
| Neon teal | `#37D5D7` | meter arcs |
| Deep night | `#010B20` | dark backgrounds (login, splash) |
| Graphite | `#0C0C0C` | primary text on white, dark cards |
| Card dark | `#151724` / `#1A1E2C` / `#202431` | dark-mode surfaces |
| Border grey | `#3B4254` | dividers on dark |

### 6.2 Semantic / status colours

| Purpose | Hex |
|---|---|
| Danger / alarm red | `#EF4C5C`, `#EA5444`, `#E02433`, `#D63E4D`, `#FF5224` |
| Warning amber | `#F9AE0D`, `#FFB007`, `#FFB84D` |
| Success green | `#1CA032`, `#44DB5E`, `#6FC7AC` |
| Info blue | `#3A9CF5`, `#3D9FFA`, `#2074C0`, `#67A4F6`, `#74B2DA` |

### 6.3 Text and neutral scale

```
Text primary     #0C0C0C        (app_block_text_color)
Text secondary   #737373        (app_label_level_2, hints)
Text tertiary    #8D8D8D        (app_edit_text_hint_color)
Lines            #DFE2E6 / #E5E8EB / #E9EAEE
Cards / surfaces #F6F6F6 / #F2F2F2 / #F7F8FB / #F7F8FC / #EFF2F5
Neutral ramp     #B0B1B6 #B3B4B9 #B5B5B5 #B9BCC2 #BEBEBE #CDCDCD #D1D1D1
                 #D5D6D8 #D8D8D8 #A9A9A9 #AAAAAA #8D8D8D #737373
Dark neutral ramp#252A3B #262935 #262B37 #272444 #272C3F #2C2F3C #2D2D37
                 #313746 #333849 #353946 #363A48 #3B4254 #41485B #43444B
                 #4B4954 #50525E #575C6E #5B6177 #646A78 #7A808A #AFB4BD
```

### 6.4 Alpha tokens actually used by the app

```
#10E2E5EC  #20E9EAEE  #33E0E0E0  #50D8D8D8  #20FFFFFF  #40FFFFFF   ← white scrims
#50000000  #15222222                                               ← black scrims
#20002060  #66002060                                               ← navy scrims
#2267A4F6  #303A9CF5  #30EF4C5C  #33EA5444  #2662FFF9  #1A2A51      ← tinted overlays
```

### 6.5 Recreating the look elsewhere

For a dashboard/web UI that matches the app:

```css
:root{
  --bg:        #010B20;   /* page background */
  --surface:   #151724;   /* cards */
  --primary:   #002060;   /* brand navy buttons */
  --accent:    #00FFF1;   /* glow cyan (active, speed arc, CTA) */
  --accent-2:  #58E5FB;
  --danger:    #EF4C5C;
  --warn:      #F9AE0D;
  --ok:        #1CA032;
  --text:      #FFFFFF;
  --text-dim:  #B0B1B6;
  --font-num:  "Bebas Neue", "BEBAS.TTF", sans-serif;   /* speed / odometer */
}
```

The dashboard numerals use Bebas Neue (`assets/fonts/BEBAS.TTF`, family name `BebasNeue`).

## 7. Full drawable inventory

`extracted/ASSET-INVENTORY.csv` lists **all 798** PNG/WEBP/JPG resources of the APK with:

```
path,name,bytes,density      e.g. res/mipmap-xxxhdpi-v4/pic_scooter.png,pic_scooter.png,300651,xxxhdpi-v4
```

Use it to locate anything that was not copied into `assets/` (tab icons, weather glyphs, onboarding
illustrations, flag sprites, …) and then pull it straight out of the APK:

```powershell
tar -xf GOGO-Connect_1.1.5_apkcube\base.apk -C _work\apk_raw res/mipmap-xxxhdpi-v4/<name>.png
```

Only the highest-density variant of each name was curated into `assets/`; the CSV still lists every
density so you can pick a smaller one for mobile UI work.


