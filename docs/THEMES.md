# FetchNet themes

FetchNet has **two kinds of theme**. They are built the same way but live apart in the code, follow different rules, and must not be mixed up.

| | Occasion themes | User themes |
|---|---|---|
| What | Christmas, Durga Puja, Valentine's Week… | Summer, Rainy, Galaxy… |
| Who picks it | The calendar (by date) | The user (Settings → Theme → Themes) |
| Priority | **First**: always wins on its days | Second: worn whenever no occasion is on |
| Light / dark | **Dark only** | Made for **light and dark** |
| Can be turned off | No | It is a choice (default: FetchNet) |
| Code | `lib/core/occasions/` | `lib/core/user_themes/` |
| Scenes | `lib/widgets/scenes/occasion_scenes.dart` | `lib/widgets/scenes/theme_scenes.dart` |

**Keep this file up to date.** Add, rename or change a theme and update its row here. `test/occasions_test.dart` fails if any `Occasion`, `OccasionLook` or `UserTheme` is missing from this file.

## How the app picks its theme

1. **An occasion is on today** (`OccasionService`): its look is worn, **always in dark**. In Settings the System / Light / Dark tiles, the Themes row, the theme tiles under it and every theme on the Themes page are disabled. A note says when the user's own theme comes back.
2. **Otherwise** the user's theme (`AppServices.userTheme`, saved as `settings.user_theme`) is worn, in the user's System / Light / Dark choice.
3. **The default** user theme is `fetchnet`: FetchNet's own violet, with no live wallpaper.

An occasion never changes the user's saved theme or light / dark choice. It only overrides them while it lasts (`AppServices.activeLook`, `AppServices.activeThemeMode`). When it ends, the app goes back exactly to what the user had.

## What a theme is made of

Both kinds are a `Look` (`lib/core/looks/look.dart`):

- **Colours** (`BrandSpec`): a four-stop gradient for buttons and highlights, with white text on it, so every stop keeps a contrast of 3:1 or more (tested). It also sets the scheme's primary and secondary for light and dark, and the hue and saturation that tint the page and card surfaces. Surfaces keep FetchNet's lightness, so text reads the same.
- **Scene**: a live wallpaper behind the page, ground scenery along the bottom, and an overlay over the page that ignores taps. The ground (`SceneFrame.bottom`) is the bottom of the screen. On phones the floating nav bar is drawn over it, so ground scenery (snow banks, leaf piles, splashes, kash grass, diyas) peeks out around the bar instead of standing on top of it, over the page. The scene is an `OccasionScene` or a `ThemeScene`. It is drawn with the shared kit in `lib/widgets/scenes/scene_layers.dart` and `nature_layers.dart`.
  - **Continuous**: every particle's position is worked out from the app's single clock (`MotionClock`), so a scene never restarts when the user changes screens, and it loops with no seam.
  - **Animations setting**: Settings → Show animations off, or the system's reduce-motion setting, holds every scene still. The colours stay.

## Occasion themes (top priority, dark only)

Moving dates (Durga Puja, Kali Puja and Diwali) are worked out from the Moon and Sun for Kolkata (`lib/core/occasions/panchang.dart`), so they need no table and no app update. `fetchnet.arijeet.in/occasions.json` can correct a date or turn a day or an occasion off (`OccasionOverrides`). The text works out its own year and anniversary count.

If a festival falls on a fixed-date occasion, the festival wins (for example, Diwali on 14 November).

| Occasion | When | Look | Colours | Wallpaper and overlay | Greeting |
|---|---|---|---|---|---|
| `newYear` | 31 Dec | `newYearEve` | Gold on midnight blue (the same colours as 1 Jan) | A calm starry night: shooting stars, gold sparks rising, glitter falling. No fireworks yet | "New Year's Eve", then a live countdown on Home: "{year} in 05:12:30" |
| | 1 Jan | `newYear` | Gold on midnight blue | Starry sky, fireworks, falling glitter. At midnight they fade in over the Eve's sky (same colours, so only the scene changes) | "Happy New Year {year}" |
| `republicDay` | 26 Jan | `republicDay` | Ashoka navy, saffron and green accents | Waving tricolour ribbons, turning Ashoka Chakra, petal shower | "India's {n}th Republic Day" |
| `valentinesWeek` | 7 Feb | `valentineRose` | Rose red | Big roses, falling rose petals | "Happy Rose Day · Day 1 of Valentine's Week" |
| | 8 Feb | `valentinePropose` | Pink and gold | Rings with diamonds, sparkles, rising hearts | "Happy Propose Day" |
| | 9 Feb | `valentineChocolate` | Chocolate and rose | Chocolate dripping from the top, falling chocolates and hearts | "Happy Chocolate Day" |
| | 10 Feb | `valentineTeddy` | Caramel and pink | Floating teddy bears, rising hearts | "Happy Teddy Day" |
| | 11 Feb | `valentinePromise` | Blue and pink | Heart lanterns rising into a starry sky | "Happy Promise Day" |
| | 12 Feb | `valentineHug` | Coral | Pairs of hearts hugging | "Happy Hug Day" |
| | 13 Feb | `valentineKiss` | Hot pink | Heart bubbles, small hearts | "Happy Kiss Day" |
| | 14 Feb | `valentine` | Deep red | A beating heart, rising hearts, sparkles | "Happy Valentine's Day" |
| `womensDay` | 8 Mar | `womensDay` | Magenta and purple | Blossoms, falling petals | "Happy Women's Day" |
| `independenceDay` | 15 Aug | `independenceDay` | Saffron and green | Kites in the sky, every one the Indian flag (tricolour with the Ashoka Chakra), a faint Ashoka Chakra, tricolour confetti | "India's {n}th Independence Day" |
| `childrensDay` | 14 Nov | `childrensDay` | Rainbow | Balloons rising, confetti | "Chacha Nehru's {n}th birth anniversary" |
| `mensDay` | 19 Nov | `mensDay` | Teal and blue | Bokeh, a slow constellation, rising light | "Happy International Men's Day" |
| `christmas` | 24–25 Dec | `christmas` | Red on pine green | Fairy lights along the top, snow banks, snowfall | "Christmas Eve", "Merry Christmas" |
| `holidays` | 26–30 Dec | `holidays` | Frosted emerald and silver | Baubles hanging from the top with a glint going round, presents along the bottom, slow snowflakes, silver sparkles | "Happy Holidays · {next year} in {n} days" |
| `durgaPuja` | Mahalaya and Devi Paksha | `mahalaya` | Pre-dawn indigo to saffron | Stars, dawn glow, kash grass, falling shiuli | "Shubho Mahalaya", "Maha Shashthi in {n} days" |
| | Shashthi – Navami | `durgaPuja` | Red and gold | Dhunuchi smoke, kash grass, shiuli and marigold petals | "Shubho Maha {tithi}" (the tithi at sunrise) |
| | Bijoya Dashami | `bijoya` | Sindoor red | Clouds of sindoor, sindoor dust, kash grass, shiuli | "Shubho Bijoya · Happy Dussehra" |
| `diwali` | The day before | `lamps` | Amber | A row of fourteen diyas, embers | "Bhoot Chaturdashi" / "Choti Diwali" |
| | Kali Puja (if it's a different day from Diwali) | `kaliPuja` | Night indigo and crimson | Fireworks, diyas, falling hibiscus (joba), embers | "Shubho Kali Puja" |
| | Diwali (and Kali Puja, if it's the same day) | `diwali` | Gold and orange | Hanging lanterns, fireworks, diyas, golden sparks | "Happy Diwali · Shubho Deepavali" (no "Lakshmi Puja": in Bengal that name is for Kojagari Lakshmi Puja, after Durga Puja) |

From 24 December to 1 January one look follows another: Christmas, the holidays, the Eve, New Year. When the day changes, a scene fades into the next over about a second and a half (`AuroraBackground`), so midnight on New Year's Eve fades into the fireworks.

### Occasion greetings (notifications, Android)

On each occasion day FetchNet sends one notification. It wishes the user and says FetchNet is celebrating. **Occasion themes only**: user themes never send one.

- **Every day has its own words.** No two days of a year say the same thing (`test/occasions_test.dart` checks every year to 2080). Days that share a look still differ: the Pujo countdown counts down, the holiday days each have their own line, and a tithi on two days (Shashthi twice in 2026, Bijoya Dashami twice in 2036) gets a second wish of its own.
- **When:** 9:00 in the phone's own time, except New Year's Day, which comes just after midnight as the year turns. Android may hold one back a few minutes to save battery.
- **How:** `lib/core/occasions/occasion_wishes.dart` writes the wishes for the next 400 days. Each launch, and whenever the website's corrections change a date, the app hands them to Android (`OccasionNotifier.kt`). Android shows each one on its day, even with FetchNet closed, and plans them again after a reboot, a time or time-zone change, or an app update. A day that went by with the phone off isn't greeted late.
- **Settings → Appearance → Occasion greetings** turns them off (on by default). Turning it on asks for notification permission.
- **Debug:** with `--dart-define=FETCHNET_DATE=…`, the previewed day's wish shows at once, and the real plan is left alone.
- **Adding an occasion:** give each of its looks (and each of its days, if it lasts several) its own wish in `OccasionWishes.of`.

## User themes (second priority, light and dark)

Picked in Settings → Theme. Three theme tiles sit under the System / Light / Dark tiles, built the same way: the first three themes (`fetchnet`, `summer`, `winter`). A chosen theme that isn't one of those takes the second place (`settingsThemeTiles`). The Themes row ("Choose from different options to match your vibe.") opens the Themes page with every theme. Both show a live preview of each theme, in light or dark as picked under Theme (System follows the device).

Toasts use the theme's own tinted surface (`surfaceContainer` in dark), so they match whatever theme is worn. So does the Material floating nav bar (`LiquidNavBar`: `surfaceContainerLow` in dark, `surfaceContainerLowest` in light). The video player's ⋮ panel is always dark: it wears `AppTheme.dark(activeLook)` and its near-black is retinted to the theme's hue. Don't hard-code FetchNet violet's surface colours in shared chrome, or they show through every theme. Don't wrap widgets in a bare `ThemeData(...)` either: it has no `BrandPalette`, so `context.brand` below it falls back to violet. Start from `AppTheme.light/dark(look)` instead.

Each theme has a signature of its own, so no two look alike. User themes are worn all day, so scenes stay light: a few dozen shapes a frame, and costly patterns (frost) are drawn once and reused.

| Theme | Colours | Wallpaper and overlay |
|---|---|---|
| `fetchnet` (default) | FetchNet violet | FetchNet's aurora (no live scene) |
| `summer` | Orange, amber and pink, sky-blue accent | The sun with turning rays, drifting clouds, rising pollen |
| `winter` | Icy blue | Frost ferns growing in from the corners with a glint running over them, icicles along the top (dripping), drifting mist. No falling snow (that's Snowfall) |
| `autumn` | Rust, orange and gold | A maple branch letting go of its leaves, leaves tumbling in the wind, a pile of fallen leaves along the bottom |
| `spring` | Fresh green and pink | A cherry branch in blossom, petals on the breeze, butterflies |
| `rainy` | Slate and teal | A grey sky, light rain, raindrops on the glass that run down and leave trails, ripples below |
| `snowfall` | Blue and periwinkle | Snow coming down thick in layers (near flakes soft and big), snow-laden pines, snow banks |
| `thunderstorm` | Storm indigo, electric yellow accent | Heavy clouds, lightning strikes and flashes, driving slanting rain |
| `avalanche` | Glacier blue and slate | A snow-capped peak against a distant range. Every 10 s a powder cloud breaks from the peak and races down its slope, throwing spray, then settles. Wind-blown snow |
| `volcano` | Lava red and orange | A volcano with a glowing crater, lava runs and a smoke plume, rising embers, falling ash |
| `desert` | Sand and terracotta, oasis-teal accent | A hazy sun, dunes and a cactus, a camel caravan crossing, blowing sand |
| `forest` | Pine green and lime | Light through the trees, rows of pines, fireflies, falling leaves |
| `ocean` | Deep sea blue and teal | Under the sea: the surface shimmering above, sunbeams, fish swimming by, swaying seaweed, rising bubbles |
| `sunset` | Pink and orange | The sun going down, pink clouds, birds flying home |
| `galaxy` | Space indigo, magenta and cyan | A ringed planet, nebulae, a sky full of stars, shooting stars |
| `aurora` | Emerald, teal and violet | Northern lights rippling over a dark ridge, stars, drifting sparkles |

## Adding or changing a theme

**An occasion theme** (dark only, by date):

1. Add the `Occasion` and its rule in `lib/core/occasions/occasions.dart`. A fixed date goes in `_fixed`. A moving one needs a calculation or a remote date.
2. Add its `OccasionLook` (colours) and `OccasionScene` in `lib/core/occasions/occasion_look.dart`.
3. Draw the scene in `lib/widgets/scenes/occasion_scenes.dart`. Design it for **dark** only.
4. Give it an icon in `lib/widgets/scenes/occasion_greeting.dart`.
5. Write its greeting notification in `lib/core/occasions/occasion_wishes.dart`, with different words for each of its days.
6. Add rows to this file. Test with `flutter run --dart-define=FETCHNET_DATE=YYYY-MM-DD`, or `--dart-define=FETCHNET_TOUR=12` to cycle every look, or `--dart-define=FETCHNET_DEMO=newyear` to play the year's end on a moving clock (Christmas Eve and Day, each holiday day, then New Year's Eve at 23:59:30 counting down to the midnight change). Both work in debug builds only; Ctrl+Alt+→ / ← steps by hand and Ctrl+Alt+0 goes back to today.

**A user theme** (chosen, light and dark):

1. Add the `UserTheme` (label, description, colours) and its `ThemeScene` in `lib/core/user_themes/user_theme.dart`.
2. Draw the scene in `lib/widgets/scenes/theme_scenes.dart`. **Check it in light and dark**: give particles `lightColors`, and keep the overlay light enough to read through.
3. Add a row to this file. Look at it on the Themes page in both light and dark.

Never put a user theme's scene in `occasion_scenes.dart`, or an occasion's in `theme_scenes.dart`. The shared drawing kit (`scene_layers.dart`, `nature_layers.dart`) is the only code the two kinds share.
