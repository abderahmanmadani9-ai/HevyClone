# Module classé (rangs) — audit du repo et plan de la Phase 1

Source des règles : la spec « Ranked Gym Tracker » (sections 1–6) et le catalogue des 40 exercices,
enregistré tel quel dans [App/Resources/ranked_exercises_male.json](../App/Resources/ranked_exercises_male.json)
(vérifié : 40 exercices, ratios strictement croissants, muscles tous dans la liste des 16).
Le nom de l'app d'inspiration n'apparaît ni dans le code, ni dans l'interface, ni dans les noms de fichiers.

## Statut (2026-12-01)

Phase 1 codée, **pas encore compilée ni testée** : il n'y a ni Mac ni Swift sous Windows, la vérification
passe par le workflow « Build IPA » de GitHub Actions (tests sur simulateur, puis IPA).

| Étape | Fait | Fichiers principaux |
| --- | --- | --- |
| 4.1 StrengthEngine | oui | `App/Domain/StrengthEngine.swift`, `Tests/StrengthEngineTests.swift`, `replica/tools/strength_reference.py` |
| 4.2 Migration v4 + bibliothèque | oui | `App/Database/AppDatabase.swift`, `App/Database/Seed.swift`, `App/Resources/ranked_exercise_aliases.json`, `Tests/RankedMigrationTests.swift` |
| PR et 1RM sur la charge effective | oui | `App/Domain/RecordEngine.swift`, `App/Domain/Metrics.swift`, `App/Repositories/RecordRepository.swift` |
| 4.3 Logger | oui | `WorkoutSession.swift`, `FinishWorkoutView.swift`, `ExerciseCardView.swift`, `WorkoutRepository.swift` |
| 4.4 Illustrations | oui (sans les images) | `App/DesignSystem/ExerciseMedia.swift`, `MISSING_ASSETS.md`, `replica/tools/missing_assets.py` |
| 4.5 Navigation + Ranks | oui | `App/Features/Root/MainChrome.swift`, `RootView.swift`, `App/Features/Ranks/*` |

Phases 2 et 3 (codées le même jour, même statut : à vérifier par la CI) :

| Élément | Fichiers principaux |
| --- | --- |
| Streak quotidien (tolérance 3 jours), XP et niveaux, quêtes solo | `App/Domain/Gamification.swift`, `App/Repositories/GamificationRepository.swift`, `App/Features/WorkoutHome/QuestsCard.swift` |
| Rank-ups historiques et courbe GSR (1M/3M/6M/1A/All) | `RankHistory` dans `Gamification.swift`, `App/Features/Ranks/GSRChart.swift` |
| Bodygraph face/dos à 16 zones colorées par rang, groupes musculaires | `App/Features/Ranks/Bodygraph.swift` |
| Header : niveau, barre XP, streak | `App/Features/Root/MainChrome.swift` |
| Célébration de fin de séance (XP, niveau, rank-ups, records) | `App/Features/History/WorkoutSummaryView.swift` |
| Health Log à 17 mensurations | `BodyRepository.swift`, `BodyViews.swift` |
| Export CSV Forge / façon Hevy / façon Strong, import Strong | `ExtrasRepository.swift`, `ImportRepository.swift`, `SettingsView.swift` |
| Calculateur de disques dans Profil, historique global des records dans Historique | `ProfileView.swift`, `App/Features/History/RecordsHistoryView.swift` |
| Retrait des badges « PRO » (zéro paywall) | `ProfileView.swift`, `BodyViews.swift`, `StatisticsView.swift` |
| Tests | `Tests/GamificationTests.swift` |

Choix faits pour ces phases :
- Rank-up (XP) : un par exercice et par séance quand le palier **ou** la division monte ; le premier log d'un exercice n'en donne pas.
- Records comptés pour l'XP et les quêtes : les 4 types de la spec (poids, 1RM, volume de série, reps au poids du corps).
- XP et niveau sont recalculés depuis l'historique : modifier ou supprimer une séance les met à jour.
- Quêtes : 3 du jour (terminer une séance, 12 séries de travail, un exercice classé) et 3 de la semaine (3 séances, 1 record, 1 rank-up). Elles n'ajoutent pas d'XP (la spec ne le prévoit pas).
- Export façon Strong : poids en kg (colonne « Weight (lbs) » pour un utilisateur en livres) et distance en km, pour que l'import relise correctement.

Écarts avec le plan ci-dessous :
- D9 : en cas de doublon de titre, le suffixe est « (2) », « (3) »… (neutre en anglais comme en français) au lieu de « (ancien) ».
- 4.2 étape 6 : les alias sont dans `App/Resources/ranked_exercise_aliases.json` (avec la table ancien id → nouvel id) ; le JSON du catalogue reste tel que fourni.
- Le design sombre de la spec (`#090C14`, `#4DA8FF`…) est appliqué au header, à la barre du bas et aux écrans de rang ; le reste de l'app garde ses couleurs actuelles.

---

## 1. Audit : ce qui existe

| Zone | Aujourd'hui | Fichiers |
| --- | --- | --- |
| Stack | SwiftUI iOS 17, GRDB/SQLite, XcodeGen, IPA construite par GitHub Actions (aucun Mac requis) | `project.yml`, `.github/workflows/ipa.yml` |
| Base | `schema.sql` = migration `v1`, puis `seed-library-v1`, `v2-app-meta`, `v3-profile-dark` | `App/Database/AppDatabase.swift` |
| Bibliothèque | 179 exercices dans `exercises.json` (id slug stable, alias FR pour la recherche). `Seed.sync` réaligne la base à chaque changement du JSON (hash FNV dans `app_meta`) ; les intégrés retirés sont **archivés** s'ils sont utilisés, supprimés sinon | `App/Resources/exercises.json`, `App/Database/Seed.swift` |
| Muscles | Enum `Muscle` à 20 valeurs (`shoulders` unique, `quadriceps`, `abdominals`…), contrainte CHECK en base | `App/Domain/Kinds.swift`, `schema.sql` |
| Équipement | `barbell, dumbbell, kettlebell, machine, plate, resistance_band, suspension, other, none` (pas de `cable`, pas de `bodyweight`) | idem |
| Types d'exercice | 8 types ; tractions et dips = `bodyweight_reps` (pas de champ poids) ; `bodyweight_assisted_reps` = poids + reps, négatif autorisé | `Kinds.swift` |
| Séries | `normal / warmup / dropset / failure`, `rpe` 6–10 par demi-points, `completed` | `workout_set` |
| Logger | PREV, minuteur de repos (défaut + par exercice), supersets, notes épinglées, calculateurs de disques et d'échauffement, PR en direct | `Features/LiveWorkout/*` |
| Records | `RecordEngine` pur et testé : `best_1rm`, `heaviest_weight`, `best_set_volume`, `most_reps`, `rep_max`… ; la 1re séance sert de base. 1RM Epley **1–12 reps seulement**, 1 rep = le poids | `Domain/RecordEngine.swift`, `Domain/Metrics.swift` |
| Poids de corps | Uniquement dans `body_measurement` (une ligne par jour) ; dernière valeur lue par `BodyRepository`. **Aucun instantané sur la séance** | `Repositories/BodyRepository.swift` |
| Mensurations | 16 colonnes + photo, déjà proches des 17 de la spec | `body_measurement` |
| Streak | **Hebdomadaire** (semaines consécutives) | `Domain/Calculators.swift` (`Streak.weeks`) |
| Carte musculaire | `MuscleHeatmap` : rectangles face/dos sur l'enum à 20 muscles (une seule zone épaules) | `DesignSystem/MuscleHeatmap.swift` |
| Photos | 120 photos JPEG du domaine public (free-exercise-db), `exercise_{id}.jpg` dans le bundle ; photo perso possible | `DesignSystem/ExercisePhoto.swift` |
| Navigation | 3 onglets : Workout, History, Profile | `Features/Root/RootView.swift` |
| Import CSV | Hevy/Forge, correspondance par titre puis par mots ; sinon crée un exercice custom | `Repositories/ImportRepository.swift` |
| Réglages | `sex` existe (migration v3) | `settings` |

## 2. Écarts avec la spec

1. **Catalogue** : 30 des 40 ids existent déjà à l'identique. 10 sont nouveaux mais ont un équivalent sous un autre id (table §4.2).
2. **Métadonnées de classement absentes** : `weightInputMode`, `bwMultiplier`, `isRanked`, ratios, repos par défaut, 16 muscles.
3. **Tractions / chin-ups / dips** n'ont pas de champ poids : impossible de saisir un lest.
4. **1RM** : la spec veut Epley plafonné à 30 reps avec RIR, appliqué à la charge effective ; l'app fait 1–12 reps sur le poids brut.
5. **Poids de corps** non figé par séance : un score passé changerait à chaque pesée.
6. **Streak** hebdomadaire → la spec veut un streak quotidien avec tolérance de 3 jours (Phase 2).
7. **Sélecteur de sexe** présent → à retirer de l'interface (la colonne reste, ignorée).
8. **Illustrations** : 30 des 40 ont une photo réelle, 10 n'ont rien ; aucune n'est dans le style anatomique 3D demandé.
9. **Navigation** : pas d'onglet Ranks, pas de FAB central, pas de header de statut.

## 3. Décisions (modifiables avant de coder)

| # | Sujet | Décision proposée | Pourquoi |
| --- | --- | --- | --- |
| D1 | Où vivent les ratios | Dans le JSON du bundle, chargé par un `StrengthCatalog` en Swift. La base ne garde que `weight_input_mode`, `bw_multiplier`, `is_ranked` sur `exercise_template` | Données statiques ; une mise à jour du JSON suffit, pas de migration |
| D2 | 16 muscles vs 20 | Nouvel enum `RankMuscle` (16) pour le classement et le Bodygraph. L'enum `Muscle` reste pour filtres, stats, récupération. Correspondance pour l'affichage : `front/side/rear_delts → shoulders`, `quads → quadriceps`, `abs → abdominals` | Aucun changement de contrainte CHECK, rien ne casse |
| D3 | `cable` / `bodyweight` | En base : `cable → machine`, `bodyweight → none`. L'icône et le libellé affichés viennent du catalogue | Évite de reconstruire la table `exercise_template` |
| D4 | Tractions, chin-ups, dips | Type `bodyweight_assisted_reps` (poids + reps, négatif = assisté) + mode `bodyweight_plus_added`. Libellé de la colonne : « +kg ». Les anciennes séries sans poids valent lest 0 | Type existant, aucune reconstruction |
| D5 | Poids de corps des scores | Nouvelle colonne `workout.bodyweight_kg`, demandée/confirmée à la fin de chaque séance, pré-remplie avec la dernière pesée. Rempli rétroactivement à la migration (pesée la plus récente ≤ date de la séance, sinon la plus proche après, sinon vide). Le score d'une série utilise le poids de **sa** séance ; le Calculator utilise le poids actuel | Un rang ne baisse pas parce qu'on a pris du poids après coup ; le graphe GSR dans le temps reste juste. La spec parle de `currentBodyweightKg` : dis-le si tu préfères tout recalculer sur le poids actuel |
| D6 | RIR | `rir = 10 − rpe` à partir du champ RPE existant (aucune colonne en plus). RPE absent → RIR 0 | Le champ RPE existe déjà et est validé |
| D7 | Formule 1RM unique | `Metrics.estimatedOneRepMax` passe à la formule de la spec (plafond 30, RIR, charge effective) et sert partout : PR, graphiques, rangs. Conséquence : 1 rep à 100 kg = 103,3 kg (et non 100) | Un seul chiffre « 1RM » dans toute l'app. Les tests existants sur l'ancienne règle 1–12 seront mis à jour |
| D8 | PR | Les 4 PR de la spec utilisent les kinds existants : `WEIGHT → heaviest_weight`, `E1RM → best_1rm`, `VOLUME → best_set_volume` (charge × reps), `REPS → most_reps` (uniquement mode `bodyweight_plus_added` avec lest 0). La règle « 1re séance = base, pas un PR » est gardée. Tous les PR sont recalculés une fois à la migration | Pas de nouvelle table, et l'historique reste cohérent avec la nouvelle formule |
| D9 | Exercices hors catalogue | Utilisés (séance ou routine) → deviennent custom (`is_custom = 1`, `is_ranked = 0`) et restent sélectionnables. Pas utilisés → supprimés. En cas de doublon de titre avec un custom existant : suffixe « (ancien) » | Conforme à la spec §4.3 (la sync actuelle les archivait et les cachait) |
| D10 | Exercices custom de l'utilisateur | Jamais renommés ni fusionnés automatiquement. Seuls les ids intégrés sont migrés | Un custom « Squat » peut être un squat Smith : fusionner fausserait le rang |
| D11 | Wood | I = [1 ; 67[, II = [67 ; 134[, III = [134 ; 200[, LP = progression 0–99 dans la division. Score 0 = non classé | Interprétation exacte des bornes de la spec |

## 4. Plan de la Phase 1 (P0 + l'écran minimal pour voir les rangs)

Ordre : chaque étape compile et passe les tests avant la suivante. Les tests tournent sur le simulateur iOS de GitHub Actions (pas de Mac ni de Swift sous Windows) : chaque étape se vérifie par un push et le run « Build IPA ».

### 4.1 `StrengthEngine` (logique pure, zéro UI) — `App/Domain/StrengthEngine.swift`
- `StrengthCatalog` : décode `ranked_exercises_male.json` (`Codable`), dictionnaire par id.
- `effectiveLoad(weightKg:, mode:, bodyweightKg:, bwMultiplier:)` — règles A.
- `e1RM(load:, reps:, rir:)` — règle B (plafond 30). Les warm-ups et les séries non cochées sont exclus par l'appelant via `workingSets(_:)`.
- `score(ratio:, ratios:)` — règle C, non plafonné au-dessus de 900.
- `rank(score:) -> Rank(tier, division?, lp)` — règle D, avec les 9 palettes (`RankTier.palette` : main, dégradé 3 stops, bordure).
- `muscleScores(bestByExercise:) -> [RankMuscle: Double]` et `gsr(_:)` — règle E (0,7 × moyenne top 2 + 0,3 × moyenne de tous ; pondération 1,3 / 0,7, moitié haute arrondie au supérieur).
- `livePRs(set:, history:)` — règle F, appuyé sur `RecordEngine`.
- `simulate(exerciseId:, weightKg:, reps:, rir:, bodyweightKg:)` pour le Calculator (n'écrit rien).

### 4.2 Migration `v4-ranked-catalog` (une transaction, dans `AppDatabase.migrator`)
1. `ALTER TABLE exercise_template ADD COLUMN weight_input_mode TEXT NOT NULL DEFAULT 'total' CHECK (...)`, `bw_multiplier REAL NOT NULL DEFAULT 0`, `is_ranked INTEGER NOT NULL DEFAULT 0`.
2. `ALTER TABLE workout ADD COLUMN bodyweight_kg REAL CHECK (bodyweight_kg IS NULL OR bodyweight_kg > 0)`, puis remplissage rétroactif (D5).
3. Fusion des anciens ids vers les ids du catalogue : `workout_exercise` et `routine_exercise` pointent sur le nouvel id ; la note épinglée, le repos et l'unité sont repris si le nouvel id n'en a pas ; les alias FR de l'ancien sont gardés pour la recherche ; l'ancien est supprimé.

   | Ancien id | Nouvel id |
   | --- | --- |
   | `incline_dumbbell_press` | `incline_dumbbell_bench_press` |
   | `cable_crossover`, `low_to_high_cable_fly` | `cable_fly` |
   | `deadlift` | `barbell_deadlift` |
   | `one_arm_dumbbell_row` | `single_arm_dumbbell_row` |
   | `overhead_press` | `barbell_overhead_press` |
   | `back_squat` | `barbell_back_squat` |
   | `front_squat` | `barbell_front_squat` |
   | `triceps_pushdown`, `rope_pushdown` | `cable_triceps_pushdown` |
   | `skull_crusher` | `ez_bar_skullcrusher` |
   | `wrist_curl` | `dumbbell_wrist_curl` |
   | `weighted_pull_up`, `assisted_pull_up` | `pull_up` (lest positif / négatif) |
   | `weighted_dip`, `assisted_dip` | `chest_dip` (lest positif / négatif) |

4. Les 30 ids identiques gardent leur historique tel quel ; seuls titre, muscles, type et métadonnées changent.
5. Les autres intégrés : D9.
6. `Seed.sync` lit désormais `ranked_exercises_male.json` (le hash surveille ce fichier) et convertit au lieu d'archiver. `exercises.json` et `make_exercises.py` sont retirés ; les alias FR passent dans une petite table `aliases` de `Seed.swift` (ou un champ `aliases` ajouté au JSON).
7. Recalcul de tous les `personal_record` avec la nouvelle formule (D7, D8).
8. Bouton **Profile › Réglages › « Réinitialiser la bibliothèque »** : relance l'étape 5 + `Seed.sync` (les customs et l'historique ne bougent pas). Confirmation avant exécution.

### 4.3 Logger (P0 restant)
- Colonne « +kg » pour le mode `bodyweight_plus_added` ; « kg / main » pour `per_hand` ; « kg / côté » pour `unilateral`.
- Repos par défaut = `defaultRestSeconds` du catalogue quand l'exercice n'a pas de repos choisi à la main.
- RPE affiché aussi en RIR (D6) si le réglage RPE est actif.
- Fin de séance : champ poids de corps obligatoire pour une séance contenant un exercice classé, pré-rempli ; il crée/met à jour la pesée du jour.
- Après la coche d'une série : bannière PR (WEIGHT / E1RM / VOLUME / REPS) et, si le rang de l'exercice monte, la bannière « Rank up » (l'écran de célébration complet est en Phase 2).

### 4.4 Illustrations — `ExerciseMediaFrame` + `MISSING_ASSETS.md`
- Recherche dans le bundle, dans l'ordre : `{id}.webp`, `{id}_0.webp`/`{id}_1.webp`, puis l'ancienne photo `exercise_{id}.jpg`, puis la photo perso. Les WebP vont dans `App/Resources/ExerciseMedia/` (le bundle iOS n'a pas de chemin `/assets/…` ; même convention de noms).
- `ExerciseMediaFrame` : fond `#F1F5F9`, rayon 12, padding 8–12, bordure `#252E47`, `contain` ; dégradé `#1A2135 → #121726` pour les images transparentes. Fallback : mini-silhouette centrée sur les `primaryMuscles` + icône d'équipement, jamais d'image cassée.
- Trois emplacements : sélecteur (48 × 48, rayon 10), logger (36 × 36, tap → bottom sheet d'aperçu sans quitter la séance), fiche exercice (16:10, toggle Début/Fin si 2 frames, rang actuel et courbe 1RM).
- `MISSING_ASSETS.md` à la racine : les 120 noms de fichiers attendus (40 × miniature + 2 frames), et pour chacun s'il existe une photo de secours. Généré par `replica/tools/missing_assets.py` (relancé en CI pour rester à jour).
- Je ne peux pas produire les illustrations anatomiques 3D : c'est à toi de les déposer dans `App/Resources/ExerciseMedia/`.

### 4.5 Navigation + écran Ranks minimal
- Header de statut 52 px : avatar et raccourci Calculator en Phase 1 ; `Lv.XX` + barre XP et le streak quotidien s'y ajoutent en Phase 2, quand leur calcul existe.
- Barre du bas : Home · Ranks · FAB `+` hexagonal `#4DA8FF` 48 × 48 · History · Profile. L'écran Workout actuel devient Home ; le FAB ouvre « Séance libre / Choisir une routine / Reprendre ».
- **Ranks › Your Rank** : bannière du rang global (GSR) aux couleurs du palier, liste des exercices classés avec rang, division et LP.
- **Ranks › Calculator** : exercice + poids + reps + RIR → 1RM, score, rang (rien n'est enregistré).
- **Ranks › Bodygraph** : visible mais rempli en Phase 2.
- Retrait du sélecteur de sexe (Profile / Onboarding).

### 4.6 Tests (Swift Testing, simulateur CI)
`Tests/StrengthEngineTests.swift`, avec des valeurs calculées par une implémentation de référence en Python (`replica/tools/strength_reference.py`), pour un homme de 80 kg :

| Cas | e1RM | Score | Rang |
| --- | --- | --- | --- |
| Développé couché 100 kg × 5, RIR 0 | 116,67 | 604,2 | Diamond I · 12 LP |
| Squat 140 kg × 3, RIR 1 | 158,67 | 644,4 | Diamond II · 33 LP |
| Traction +10 kg × 8 | 114,00 | 469,4 | Gold III · 8 LP |
| Curl haltères 16 kg/main × 10 | 42,67 | 433,3 | Gold II · 0 LP |
| Soulevé de terre 300 kg × 1 | 310,00 | 1141,7 | Olympian · 241 LP |

Plus : bornes (ratio 0, juste sous `ratios[0]`, exactement sur chaque ancre, au-delà de `ratios[8]`), plafond de 30 reps, exclusion des warm-ups et des séries non cochées, score musculaire avec 0/1/2/n exercices, GSR avec un nombre pair et impair de muscles, les 4 PR, et des tests de migration : une base `v3` avec de l'historique sur `deadlift`, `weighted_pull_up` et un exercice hors catalogue → aucune série perdue, ids remappés, l'exercice hors catalogue devenu custom.

## 5. Hors Phase 1

- **Phase 2 (P1)** : Bodygraph SVG face/dos à 16 zones colorées par rang, graphique « GSR Over Time » (1M/3M/6M/1A/All), streak quotidien avec tolérance de 3 jours, XP et niveaux (100/séance, 10/série de travail, 50/PR, 150/rank up ; palier 500 + (niveau − 1) × 150), quêtes solo, écran de célébration de fin de séance.
- **Phase 3 (P2)** : Health Log dans le nouveau design (les colonnes de `body_measurement` couvrent déjà les 17 mensurations), export CSV compatible Strong, calculateur de disques dans le nouveau design.

## 6. Points à trancher (sinon je garde la proposition)

1. **D5** : scores sur le poids de corps de la séance (proposé) ou recalcul de tout sur le poids actuel (lecture littérale de la spec) ?
2. **D9** : la bibliothèque passe de 179 à 40 exercices. Les ~130 non utilisés (cardio, gainage, étirements, machines…) disparaissent et se recréent en custom au besoin. Variante : les garder comme exercices intégrés non classés.
3. **Rank up et XP** (Phase 2) : je compte un rank up quand le palier **ou** la division d'un exercice monte. Si seul le changement de palier doit compter, dis-le.
