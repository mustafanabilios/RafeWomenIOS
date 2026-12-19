# Rafe 1.0.2: barcode card, nutrition label, Garden stats, kind word

`app-store.json` keeps `submit_for_review` off, so a Codemagic build of this version goes to TestFlight only, with the "What to Test" notes. Turn it on (and add What's New and the page fields, like 1.0.1) when the release is ready.

## What's in 1.0.2

| Change | Where |
|---|---|
| Barcode result card: kcal for the portion first, serving / 100 g / Custom, servings stepper, "Add to <meal>", camera keeps running, torch, 44 pt controls | `RafeWomen/Meals/BarcodeScanner.swift` |
| Nutrition label mode inside the scanner, on the same camera; a missed code carries over so the product is remembered | `RafeWomen/Meals/BarcodeScanner.swift` |
| A free scan is spent when food is added, not when the scanner opens | `AddMealSheet.swift`, `BarcodeScanner.swift` |
| Label form: "Keep in my Pantry" starts off | `NutritionLabelFormView.swift` |
| Garden stats: every number in ink, colour in the small mark beside it | `GardenCardSheet.swift` |
| Kind word: new sheet (app icon in a small meadow, warm copy, one tap to the App Store review page), asked after a meal on the 3rd, 10th and 30th logged day; one-tap card on You | `KindWord.swift`, `RootView.swift`, `YouView.swift` |

## Kind word rules

- Asked after a meal lands on Home, on her 3rd, 10th and 30th day with a logged meal. Never in the first session, never over another sheet or Pro offer, never twice in 30 days, three asks at most, never again once she has gone to the App Store or written to support.
- No longer asked right after the Harvest's Pro choice.
- The button opens `https://apps.apple.com/app/id6821346711?action=write-review` directly. Apple advises against calling the system review prompt from a button, because it may not appear.
- You page: "Give Rafe a kind word" is always there, one tap to the same page. A long press previews the sheet.
