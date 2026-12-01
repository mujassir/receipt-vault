# Receipt Vault — Spec (v1.2)

iPhone app for keeping proof of everyday payments: bank transfers, grocery receipts and parking tickets. Local-first, no account, no backend, no ads, no record limits.

## Phase 1 scope

**Priority receipt types:**
1. **Bank transfers**: money sent from a bank or wallet app (Al Rajhi, SNB, STC Pay, …), usually a screenshot. Main uses: **loans to friends and family** (track who owes what) and **service payments** (plumber, driver, tutor, …).
2. **Grocery receipts**: supermarket and hypermarket till receipts.
3. **Parking tickets**: paid parking receipts (mall car parks, Mawgif, …).
4. **Other**: any other receipt.

**In:** the four receipt types, OCR, Share Extension, search and filters, loans-owed tracking, export/backup, app lock.
**Out for now:** products, categories, warranties, returns, dashboard, notifications, Arabic/RTL UI, cloud sync, accounts, Android. Product and category models stay in the database schema, unused, so they can return without a migration.

Phase 1 UI text is in English only. Keep all strings in localization files so Arabic can be added later. OCR reads both English and Arabic text.

## Features

### Adding receipts
- Add a receipt from the Scan tab (camera (VisionKit document scanner: crop, perspective, enhance), one photo from Photos, Files, or the Share Sheet (images and PDFs).
- **Find Receipts in Photos** (in the + menu): scans the photo library on-device for a chosen period (1 month, 3 months, 1 year, all). It skips photos with little text, then runs OCR on the rest and keeps those that read like a receipt. It shows progress and a live count, then a grid of the receipts it found (all selected; tap to deselect, touch and hold to preview). Selected photos are added as receipts, pre-filled from OCR. Photos already added are skipped on later scans (`sourceAssetID`). Needs Photos access; works with limited access too.
- Run OCR on-device with Vision (English and Arabic, Arabic digits). The parser detects the type and suggests the fields below. OCR only fills empty fields; the user reviews and corrects every value. Keep the original file and the recognized text (used for search).

### Bank transfers
- Fields: purpose (Loan to friend/family, Service payment, Other), paid to / lent to, amount, currency, date, bank/wallet, account last 4 digits (never the full IBAN), transfer reference, notes.
- Loans: a Repaid toggle with a repaid date, settable from the receipt screen.
- The receipts list shows an "Owed to you" summary: the total of unpaid loans per currency, plus a Loans Owed filter.
- OCR detects transfers from keywords (transfer, beneficiary, IBAN, تحويل, المستفيد, …) and known Saudi banks and wallets, and marks a transfer as a loan when it mentions loan/قرض/سلفة.

### Grocery
- Fields: store, total, currency, date, VAT, receipt/invoice number, notes.
- OCR detects grocery receipts from supermarket keywords and chain names (Panda, Tamimi, Danube, Othaim, Lulu, Carrefour, BinDawood, Nesto, …, in English and Arabic).

### Parking
- Fields: location/operator, fee, currency, date, plate number, ticket number, VAT, notes.
- OCR detects parking from keywords (parking, car park, Mawgif, entry/exit time, موقف, …) and reads the plate and ticket number.

### Other
- Fields: store, total, currency, date, VAT, receipt number, notes.

### List, search, viewing
- Filter chips: All, Transfer, Parking, Other, Loans Owed (grocery receipts appear under All).
- Search across name, bank, reference, plate, notes, tags and OCR text. Works offline.
- View with zoom, share, edit, and delete (deleting also removes the file).

### Export & backup (next)
- Export a receipt as PDF or image. Export all records as CSV.
- Full backup and restore of the metadata and all files, using a versioned format.

### Settings & security
- Currencies: one primary currency (default for new records) and up to 3 secondary currencies, both chosen from a searchable list of all ISO currencies. Currency pickers show primary and secondary first, plus "Other Currency…" with search.
- Storage used, About.
- Optional Face ID / Touch ID lock with a timeout (next).
- Use iOS file protection on stored files. Never write receipt contents to logs. No ad or tracking SDKs.

## Architecture

| Layer | Choice |
|---|---|
| UI | SwiftUI (iOS 18+) |
| Persistence | SwiftData, store in the App Group |
| OCR | Vision `VNRecognizeTextRequest` plus a heuristic parser (`ReceiptParser`); manual entry when OCR fails |
| Docs/images | PDFKit, VisionKit, ImageIO |
| Targets | App (`com.mujassir.receiptvault`) + Share Extension (`com.mujassir.receiptvault.share`) |

### Storage: App Group container

All data goes in the App Group container `group.com.mujassir.receiptvault`, not the app's own sandbox.

```
<AppGroup>/
  Library/Application Support/
    Database/        persistent store
    Receipts/        original images and PDFs
  Library/Caches/
    Thumbnails/      can be regenerated; left out of backups
  Inbox/             Share Extension drops files here
```

- Store paths relative to the container. Never store absolute paths or file contents in the database.
- The Share Extension accepts images and PDFs and writes only to `Inbox/`. The main app opens each inbox file in the review screen (with OCR) when it launches or comes to the foreground, then removes it, so the two processes never write the database at the same time.

## Data model

| Entity | Fields |
|---|---|
| Receipt | id, type (transfer/grocery/parking/purchase=Other), merchant, purchaseDate, amount, currency, tax, reference, beneficiary, bank, accountHint, purpose (loan/service/other), isRepaid, repaidDate, plate, sourceAssetID, documentPath, ocrText, notes, tags, createdAt, updatedAt |
| Product, Category, ProductPhoto, Warranty, ReturnRecord | Dormant: kept in the schema, no UI |

- Use stable UUIDs everywhere, so records can sync in a later phase.
- For transfers, `merchant` mirrors `beneficiary` so lists and search treat all types alike.
- Fields that don't belong to the chosen type are cleared on save.

## Acceptance criteria

- Unlimited records with no payment or account.
- OCR suggests the type and values for transfer screenshots, grocery receipts and parking tickets, and the user can correct every field.
- Loans can be marked repaid, and the unpaid total per currency is visible on the list.
- A file shared from another app reaches `Inbox/` and appears in the app for review.
- Search, filters and viewing work offline.
- Export and backup/restore work end to end.
- The app never requests notification permission.

## Build order

1. ✅ Project setup, App Group, persistence, file storage
2. ✅ Receipt capture and import, Share Extension
3. ✅ OCR and review (transfers, grocery, parking)
4. ✅ Receipt types, loans owed, filters, search
5. Export and backup
6. Face ID lock
7. Security, accessibility, testing, App Store prep

## Later phases (not in v1)

- **Phase 2:** products and categories (returning), warranties and returns, dashboard, local notifications (e.g. loan reminders), Arabic UI and RTL, AI extraction, optional CloudKit sync, family sharing.
- **Phase 3:** email receipt import, online order integration, reports, insurance documents, Shortcuts/App Intents.
