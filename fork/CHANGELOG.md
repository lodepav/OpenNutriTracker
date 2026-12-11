# OpenBite releases

Written by fork/tools/release_notes.dart at each release (D16).

## 1.7.1 · 2026-12-11

Based on OpenNutriTracker 2.7.0.

### Fixes and changes

- Diary selection shows the picked foods' nutrients
- Diary day totals switch between Eaten and Left

## 1.7.0 · 2026-12-08

Based on OpenNutriTracker 2.7.0.

### New

- Home, Diary and every other page show a day's targets from one function

## 1.6.0 · 2026-12-07

Based on OpenNutriTracker 2.7.0.

### New

- Quick add takes more nutrients, review fixes for OFF corrections and salt input
- edited OFF products stick, fibre-aware energy check, salt in g, OFF corrections

## 1.5.0 · 2026-12-05

Based on OpenNutriTracker 2.7.0.

### New

- partial nutrient totals, local-first typed meals, logged foods first in search

### Fixes and changes

- review fixes since 1.2.2, bulk fat over counted from the lowered target, Home reloads after body fat

## 1.4.0 · 2026-12-03

Based on OpenNutriTracker 2.7.0.

### New

- a box that lost only its last writes can be cut back to what still reads, with a copy kept
- the macro widget lists the macros in the app's macro order
- a food search with few Open Food Facts hits also matches its words inside brand names
- the macro widget places two cells by two rows, one row four wide stays side by side
- Measure on Home and on the + sheet opens Add measurements, in place of Activity

### Fixes and changes

- addressable 2.10.0 for the dependency scan
- the macro widget reorders as soon as the order is picked in Settings

## 1.3.0 · 2026-11-29

Based on OpenNutriTracker 2.7.0.

### New

- repeating a meal drops its planned foods, fat holds on a cut and takes a share of a bulk
- today's carb target gives up what protein and fat go over

### Fixes and changes

- the upgrade test reads a 1.3.0 macro program as stored
- the macro widget fits one launcher row, four cells wide

## 1.2.2 · 2026-11-28

Based on OpenNutriTracker 2.7.0.

### Fixes and changes

- review fixes since 1.1.0, week and month bars leave out a part-logged today, Hevy's own calories beat a tracker's
- Health Connect workouts from Zepp import with their active calories
- Undo bars always go after 5 s

## 1.2.1 · 2026-11-28

Based on OpenNutriTracker 2.7.0.

### Fixes and changes

- charts read at a glance at every range, font and theme; Home macros follow Left/Eaten

## 1.2.0 · 2026-11-28

Based on OpenNutriTracker 2.7.0.

### New

- a two-sided weight trend for charts, the check-in and the Goal planner

### Fixes and changes

- bundled suite in 3:20 instead of 4:04, and four bundled-only test leaks fixed
- journeys for yesterday, a copied meal, an offline barcode and a check-in by hand
- scripted journey check for a common day and the owner's day

## 1.1.1 · 2026-11-23

Based on OpenNutriTracker 2.7.0.

### Fixes and changes

- cut copy the critique and audit rounds overexplained

## 1.1.0 · 2026-11-22

Based on OpenNutriTracker 2.7.0.

### New

- a full MacroFactor import brings steps, targets, check-ins, weight and whole days (D69)
- Home's weight tile reloads after an import, the post-break trend restarts a week on (D68)
- docs up to date with 1.0.0
- hold the estimate through an intake change, ask about half-logged days

### Fixes and changes

- the camera prompt's permission_handler packages are reviewed
- review fixes since the tooling review, restores never let leaving the demo wipe real data
- fix every leftover from the six uncovered page groups
- audit rounds 3 and 4 on the six uncovered page groups
- critique and audit fixes on the six page groups reviews never covered
- Home's bars and Expenditure tile reload, verify runs under Honolulu
- UX review fixes for the check-in card and target ruler, D64 ramp open item
- partly logged days asked about, 0.5 kg target slider, dish names and oil answer
- upgrade fixture dates read back in any time zone

## 1.0.0 · 2026-11-19

Based on OpenNutriTracker 2.7.0.

### New

- D42 and D43
- the Edit item dialog takes its amount with the food page's picker in the logged unit, and a goal that exists is edited from its plan
- the size of the misses, weekdays against their own goal, what the weekend gives back, why a check-in moved the target, waist beside trend weight
- Trends keeps its range, the recipe + names its meal, Copy day opens on tomorrow, search finds key, model and photo, the update download can be cancelled, own portions have a remove button
- the backup's state shows on Settings and Home, and restored reminders ask for the notification permission
- automatic check-ins run without Home's card, settings open the check-in, and its buttons are pinned
- Home's Weigh in tile opens the dialog over Home, and the weigh-in reminder's tap opens it too
- the food page and Quick add end with Undo, and a food already in the meal is added without asking
- the meal is a chip on search and Recent foods, and the centre + says it adds to today
- the Edit item dialog selects the amount on tap and offers a meal's leftovers itself
- Log with AI has a meal chip, an Undo after Log, and shows the photo notice once per destination
- the backup carries the reminders, the meal groups and the meal-photo switch

### Fixes and changes

- live label reader eval
- review and UX review fixes
- the Weighed chip keeps a plate's oil
- body comparison answers parse; short weight notes weigh their food
- Haiku baseline and live checks
- a value axis on the Calories and Energy balance charts
- one goal summary for every goal tile and card
- the user's decisions and one tile widget
- review fixes since 8793376f
- audit round 5 fixes
- audit round 4 fixes
- second round of critique fixes
- first round of critique fixes
- third round of audit fixes
- two rounds of page audit fixes
- Trends fourth critique round
- last clear-cut critique issues on Add, Settings, Diary and Trends
- Trends third critique round
- Trends second critique round, and the food page at 2x
- second critique round on Home, Diary, Add flow, You and Settings
- You tab fits large text and says what the plan does
- Add flow fits large text and reads in words
- Diary reads in words and gathers its day actions in one menu
- Home reads in words, says Activity, and starts without Search and Recent foods
- Trends opens on six tiles, says its span once and reads in words
- split weighed foods, plate breakdowns and bare numbers no longer double count; 173 more everyday rows
- a scorer for weighed own meals and the idea 7 results
- borscht, burger, elk and breaded chicken find their rows, seaweed salad added, the eval scores weighed plates
- a release checks the manifest and the sources before it builds, and leaves the strict suite to GitHub
- an edited goal keeps its diet breaks and shows one row per stretch, a dismissed backup failure stays quiet while it repeats, the Edit item dialog keeps its width
- a begun goal on plan, opened and saved unchanged, keeps its end date
- the Edit item dialog opens a stored portion entry in grams when the food cannot name it, and OK without a change keeps the logged unit
- verify warns when GitHub's Fork checks didn't follow the last push
- the decision index lists D53
- a photo review's amount rules are a controller with unit tests
- a fork PR that lands on develop is taken then, by steps rehearsed twice
- Trends and the You tab are fork-owned copies, upstream's pages are back to v2.7.0
- the goal planner's calories and grams come from tested functions
- the seam list is a quarter shorter and the feature list matches 0.13.0
- two reports show what upstream has coming and which of our PRs landed
- an update is tested against every stored fork setting, from the next release on
- the checks can no longer start a billed AI run
- a past day's goal no longer includes today's burned calories
- a regression snapshot of what the user sees, and a stored-fields list
- the scanner's manual-entry button clears the navigation bar

## 0.13.0 · 2026-11-11

Based on OpenNutriTracker 2.7.0.

### New

- the model is told each thing once, in the tool's field texts and the typed prompt

## 0.12.0 · 2026-11-11

Based on OpenNutriTracker 2.7.0.

### New

- a photo's review takes the whole screen

## 0.11.0 · 2026-11-11

Based on OpenNutriTracker 2.7.0.

### New

- a photo's amounts sized the way you usually correct each food, a cooking fat question, note chips, and an amount question in the model's words
- table fixes, 26 dishes, European pieces, and a photo's review gets a Size, one amount question and your earlier amounts

### Fixes and changes

- the cooking fat question skips foods that hold their fat and still asks for those fried without it, and the amount question keeps numbers in a food's name

## 0.10.1 · 2026-11-10

Based on OpenNutriTracker 2.7.0.

### Fixes and changes

- AI key labels readable at large text
- battered vegetables off branded snack rows, the review agrees with itself and the Diary's units, a breakdown keeps its portion

## 0.10.0 · 2026-11-10

Based on OpenNutriTracker 2.7.0.

### New

- photo foods land on the right rows, and Google Gemini is a choice in AI settings
- a photo with no note gets estimated grams

### Fixes and changes

- chicken shashlik counted as skinless thigh
- 14 features marked sent upstream (#1603–#1616)
- the fork's features, marked fork only or upstream candidate
- Home's Photo log follows the AI switch

## 0.9.1 · 2026-11-09

Based on OpenNutriTracker 2.7.0.

### Fixes and changes

- no tips, so no billing permission
- a drink beside a dish made with it stays
- a photo's plate size, tried and dropped
- a broken-down dish's parts go, a product needs half the food's words
- a dish the read names starts at its plate, four home dishes, mixed salads one entry
- ready foods before powders, no dish beside its parts, 43 eval photos
- a bowl's foods fill the bowl; mapped names match by words; brand words are not a brand
- typed meals in English, whole dish aliases, plain meats, egg halves
- garlic starts at a clove or two; chłodnik is found under the names a model gives it
- spaghetti finds pasta, a pizza slice its piece; tests stop leaving .hive files
- a main dish with no amount and no serving starts at a plate
- chłodnik and pork cutlets dishes; step 3 and step 4 round 1 results
- the credits plan gives step 2's result, so step 4 iterates on live calls
- the updater falls back to GitHub's API link when the download link fails

### From OpenNutriTracker

- upstream release v2.7.0

## 0.9.0 · 2026-11-08

Based on OpenNutriTracker 2.6.0.

### New

- the amount picker and own portions, Log with AI's review read as the Diary, fat follows the goal, a visual weekly report, photo foods as eaten, 5 automatic backups

### Fixes and changes

- the credits plan gives its results, measured costs and decisions
- a photo's soup keeps its sausage, olives and pickles, croutons and herbs start at a pinch, a lemon or bread slice finds the food
- a photo's eggs log as eggs, a soup as one bowl with what is in it, chicken cutlets by the cutlet
- the credits plan for live AI evals, and runs that report their cost, a tune/held photo split and a merge of repeated runs
- the plus logs your own portion at its weight, a remembered portion survives hydration, cooked fish ranks above raw

## 0.8.0 · 2026-11-02

Based on OpenNutriTracker 2.6.0.

### New

- Home says when a phase moved your goal, from what to what, and the unused pace, phases and expenditure cards are gone

### Fixes and changes

- a review of every part of the fork, screen by screen; figures, dates and goals say what they do, failures say so, Undo holds, and dead code is gone
- the macro order now reaches the Diary's day totals and sort menu, the nutrient explorer and the weekday table

## 0.7.1 · 2026-11-01

Based on OpenNutriTracker 2.6.0.

### Fixes and changes

- burgers count their patties once, cheese sauce and tortillas read closer to the menu, and the upgrade test no longer flakes
- a note weighing one food keeps the other foods' estimates, and a count of patties stays one burger with that many patties
- restaurant meals read closer to their menus: weights inside a name, bones, kitchen fries, whole pizzas, grilled meat portions, beef borscht
- a photo note's weight first or last is the total of the several things it names
- a dish named with a weight in a photo note is split into its foods and adds up to that weight
- strength gets its own Home section, salt on the Diary, a small pace stays Maintain, a diary basket survives planning

## 0.7.0 · 2026-11-01

Based on OpenNutriTracker 2.6.0.

### New

- Home gets recent foods, repeat a meal, up next and a way into the meal plan and recurring meals
- a tap selects on the Diary, and Home leads with quick actions, today's diary off by default

### Fixes and changes

- code and UX review fixes for Home's quick sections and the meal plan
- a shared meal's code is not imported while choosing foods for the plan
- the APK carries arm64 libraries only, 11 MB smaller

## 0.6.1 · 2026-10-31

Based on OpenNutriTracker 2.6.0.

### Fixes and changes

- a known vulnerability shows up with the next push
- food on a plate logs cooked, not a packet's dry values
- CI on fork/main, and every screen has a UX check or a reason
- checks run before every push, and each release's data stays readable
- the emulator boots on the host GPU

## 0.6.0 · 2026-10-31

Based on OpenNutriTracker 2.6.0.

### New

- phase sharing and strength suggestions with Go Hevier

## 0.5.2 · 2026-10-31

Based on OpenNutriTracker 2.6.0.

### Fixes and changes

- cards for check-in history, expenditure settings, planner target
- water and fasting off by default, check-in sections
- salt instead of sodium in the stats

## 0.5.1 · 2026-10-31

Based on OpenNutriTracker 2.6.0.

### Fixes and changes

- more everyday rows, one serving per photo
- broth, coconut milk, crème brûlée and the goal tile
- review fixes, Undo on more logs, and world-cuisines rows
- UX checks a test can run, and large-text fixes they found
- a food's lighter make, Canadian bacon and a dry mix trail its everyday row
- a photo named without an amount lists a salad's dressing and a dish's foods

### From OpenNutriTracker

- upstream release v2.6.0

## 0.5.0 · 2026-10-30

Based on OpenNutriTracker 2.5.0.

### New

- a photo named without an amount gets estimated grams; read meals take own foods only by name
- a break in logging holds the target for a week; waist to height on Trends and Home

### Fixes and changes

- a food row's plus logs it at once, with an Undo; the row opens its page
- an Undo takes off what is stored; the goals' Undo bar stops listening once its screen is gone
- Trends keeps its cards while scrolled past, so the way back up no longer stutters
- copy or move foods to any day and meal from one sheet, a one-tap meal change, selecting on the Diary, Undo on every copy and move
- the whole Diary page swipes to the previous or next day, tomorrow too

## 0.4.2 · 2026-10-30

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- Future goals: plan goals to follow the running one, each starting on its day (Up next, a goal calendar, Carried over settings); every goal has its own pace or length, maintenance from 1 to 52 weeks; tap the running goal to edit, complete or remove it, with Undo

## 0.4.1 · 2026-10-29

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- The planner shows a Formula target as Home computes it

## 0.4.0 · 2026-10-29

Based on OpenNutriTracker 2.5.0.

### New

- a photo note's weights are kept

### Fixes and changes

- a dish the AI lists is one card; more plate weights read

## 0.3.11 · 2026-10-29

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- Use the shared photo
- a share and the Photo log shortcut wait for send
- implement-review of everything since the last code review
- AI add on the + sheet and search, and an AI screen led by photo buttons

## 0.3.10 · 2026-10-29

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- each AI model row shows its eval rating and price tier
- GPT-6 luna and GPT-6.1 terra replace the GPT-5.6 pair
- a rate-limited AI read is asked once more
- "Name the dish" reads the photo again with a note
- a photo read knows the user's saved dish names
- a photo keeps a part count the note states
- a breakdown weighs the amount stated, and a photo's the plate shown

## 0.3.9 · 2026-10-27

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- UI consistency review fixes

## 0.3.8 · 2026-10-27

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- calorie target and expenditure in onboarding
- launcher shortcuts and sharing into the app

## 0.3.7 · 2026-10-27

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- chart touch, daily dots, left and right range
- search review fixes

## 0.3.6 · 2026-10-27

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- grouped search, the food as eaten first

## 0.3.5 · 2026-10-26

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- journey rounds 8-12 fixes
- implement-review fixes since the redesign review
- compare progress photos' body composition with AI, with certainty
- left vs right measurements; Trends tiles addable to Home

## 0.3.4 · 2026-10-26

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- one password for both apps' releases
- arrange, hide and add back Home's and Trends' tiles and sections

## 0.3.3 · 2026-10-26

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- the Goal tile's bar shows before Goal progress is opened
- the Expenditure chart fits the estimate, logged in the touch

## 0.3.2 · 2026-10-26

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- how each diet phase went against its plan
- logging completeness, scale swings, fibre/sugars/sodium trends
- top foods on Calories, weekends, macro goal days, protein per kg
- a macro's page lists its top foods
- more on the Energy balance page
- food thumbnails stay in color
- trend charts fit the period's lowest and highest
- bottom sheets clear the navigation bar

## 0.3.1 · 2026-10-26

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- behind the plan counts from the last pace change
- the Expenditure axis fits its numbers at a large font
- round-3 UX fixes for the Weight and Goal pages
- the round-3 UX review's Expenditure and Calories fixes
- the Weight trend page's insights and a Goal progress page
- the Expenditure and Calories trend pages

## 0.3.0 · 2026-10-26

Based on OpenNutriTracker 2.5.0.

### New

- D23 and the upstream-copies check

### Fixes and changes

- the release script catches up with origin by itself
- Settings in parts
- paletteOf in lib/fork
- fork tests out of upstream test files
- the bulk-add copy in three files
- translation overlay and one-call fork start-up
- food search, recipe row, meal card, add activity and activity list as fork-owned copies (D23)
- fasting, weight history and onboarding's About you as fork-owned copies (D23)
- the diary's day card as a fork-owned copy (D23)
- Home's dashboard, meal lists and intake card as fork-owned copies (D23)
- the add and bulk-add screens as fork-owned copies (D23)
- Settings as a fork-owned copy (D23)
- Show water and Show fasting switches
- Home tiles open Trends pages, cycle switch for women, Settings apart from Tools
- page lists clear the navigation bar; macros on their own line in recipe and custom food rows

## 0.2.2 · 2026-10-26

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- implement-review fixes over the redesign
- the planner's goal as Home's, typed and clearable targets, energy units on tiles and totals, phase limits explained
- UX journey fixes for logging, custom foods, Settings and Fits
- weigh-ins edited and undone, one weight encoding, settings-made check-ins say what changed, Trends at 200%
- UX review fixes on the Settings pages, goals, activity, Health Connect and Profiles
- UX review fixes on the redesigned pages
- the goal page leads with today's goal and three steps
- the custom food form reads like a nutrition label
- quick add is one big energy figure or the macros' sum
- the builder takes amounts in place and saves from a totals bar
- Profiles as cards, goal, trend and days logged
- Health Connect as a card to tick for each thing that syncs
- Food databases as one card, a tag for each
- Nutrient goals as bars against the goals, Edit opens the list
- Accent colour as MacroFactor's, a preview and round swatches
- Data as its own page, backup, in, out, start over
- Settings as MacroFactor's, a page for each section, with search
- Add activity as MacroFactor's, the list with a duration pop-up
- the + sheet starts with search and the meal as chips
- the recipe page logs a chosen portion; the recipes list shows kinds and logs a serving
- the food page shows its kind, the energy by macro, the day after adding and the meal beside Add
- the You tab as MacroFactor's, profile row, four tiles and grouped lists
- Fasting as MacroFactor's, a ring, plan chips and the last seven fasts
- weight history shows the trend over the weigh-ins and swipes a weigh-in away
- the foods behind a macro switch between the energy and the macros
- yogurt shows 🥛
- the recipe tab shows a food's kind, not its photo
- Home in one card with the week, and 2×2 tiles
- Trends after MacroFactor, a grid of tiles, a page each, the energy stacked by macro
- the Diary after MacroFactor, a week of day rings, the day's totals, the meals as a timeline
- an Open Food Facts product's row shows its kind, not its packshot
- compact search rows, history at its last amounts, then favourites
- shorter food rows with their macros
- review fixes for recovery, backups, leftovers and check-in
- left and right arm and thigh measurements

## 0.2.1 · 2026-10-25

Based on OpenNutriTracker 2.5.0.

### Fixes and changes

- the release stops when fork/main moved on
- an added weigh-in refreshes Home, the delete's Undo goes after its time
- Trends' calorie summary and tooltip cut energy as energyValue does
- Trends' daily average rounds, as the weekly report does
- Home shows the weight a deleted weigh-in leaves, the check-in's rows add up, the recovery text names a button
- UX round 5's weigh-in, first check-in, weigh-in delete, recovery text and dev Updates wording
- the Weight card's rate agrees with the Goal planner's; the dashed line passes 3:1
- the recovery screen restores the automatic backup or starts again
- the Weight chart's legend, and its rate from the smoothed trend, never -0.0
- test-fast regenerates the strings
- an Updates row with the version, a typed weigh-in, a readable doubtful match
- the add snackbar names the meal; Log 1 item
- UX round 3's kJ wording, import headline and plurals
- the Health Connect note sits under the weight it filled
- the import says what it finds already here, and a profile's deleted data takes the fork's boxes with it
- an unstated amount is 3.5 oz for imperial, onboarding offers the weight from Health Connect
- UX fixes, the onboarding Overview's macros, typed birth dates, 2.2 g/kg protein per lb in pounds, icons for imported foods
- chart tooltips name and round each number, no line to the axis, empty ranges say so
- recipe servings, labels, the check-in's change, Trends' outlook and legend, the missing-info text

## 0.2.0 · 2026-10-25

Based on OpenNutriTracker 2.5.0.

### New

- goal changes at once, logging-gap guard (D18), round-2 review fixes
- expenditure and check-in settings, activity, days left out

### Fixes and changes

- diet phases to a weight, deferred review items
- review round 4 simplification
- review round 3 tests
- review round 2 fixes
- review round 1 fixes
- "Fits what's left" over the add-meal recents
- weight milestones in the goal planner; diet phases until a weight
- kJ in meal headers, meal detail, Trends summary; onboarding badge wraps
- review fixes for repeating planned foods
- repeat a planned food on chosen weekdays
- chosen segment contrast
- usual portion from the diary, calorie chart summary
- edit dialog, plurals, dates, search macros
- UX standards, review loop and two rounds of fixes
- second UX review fixes
- macro order, diary by the hour, MacroFactor import in one go

## 0.1.0 · 2026-10-24

Based on OpenNutriTracker 2.5.0.

### New

- GitHub releases and an in-app updater (D16)

### Fixes and changes

- bare potato logs plain boiled potatoes
- bare names log their everyday row
- bare egg and pizza log the everyday row
- bare lasagna logs a homemade beef lasagna
- less frequent dishes from the user's log
- search and AI checks on the user's own log
- iLunch recognition, fork dishes and shorter names
- phase switch test, single target restore
- second whole-fork review fixes
- whole-fork review fixes
- photo notes, kcal, names, hard notes, typed meals and variance checks
- real-model replay checks and tuning
- round 6 review fixes
- MacroFactor round 6
- MacroFactor round 5
- MacroFactor round 4
- MacroFactor round 3
- MacroFactor round 2
- more from MacroFactor
- copy label, export name, restored settings applied live
- copy entries, OFF review, backup profile and onboarding restore
- Offer a saved custom food to Open Food Facts as the user's own account
- Save bulk add's rows as a recipe, and read a recipe link's ingredients
- The label button hides where the app's services are not set up
- The dev entry turns the fake AI on, as main does
- Read a nutrition label into the custom-food form with the chosen model
- The contributions list opens a food's details
- The weight tile shows only where the import was started
- The section menu test looks for Copy…
- Never prune the backup just written
- Phase 2 backup done (S21-S23, carried import fixes)
- Name the fork OpenBite (D8, S20)
- A shorter title, totals as the tile shows them, and <1 g for a trace
- Carry feat/nutrient-contributions
- Rank the recents by the meal being added to
- Release checks for secrets, dependencies and the APK
- Record the per-profile adaptive state
- Record phase 3 done and phase 2 waiting on v2.5.0
- Say in the photo sheet that the meal photo is kept
- The fake AI reads a photo's note; record the photo + note check (phase 1.1)
- Offer a breakdown only on an unmatched or weak row, never on a confident product (phase 1c)
- Match Latvian letters to plain ones in dish search (phase 1c.5)
- Credit BLS and USDA on the licence page; check staple foods resolve from the table (phase 1b)

### From OpenNutriTracker

- upstream release v2.5.0
