# Receipt Vault — Spec (v1.1)

iPhone app for storing receipts, products, warranties and return deadlines. Local-first, no account, no backend, no ads, no record limits.

## Phase 1 scope

**In:** receipts, products, warranties, returns, search, dashboard, export/backup, Share Extension, app lock.
**Out:** notifications, Arabic/RTL, cloud sync, accounts, family sharing, AI chat, email/merchant import, Android.

Phase 1 UI text is in English only. Keep all strings in localization files so Arabic can be added later.

## Features

### Receipts
- Two receipt types: **Purchase** (store/till receipt or invoice) and **Bank transfer** (a bank or wallet transfer confirmation, usually a screenshot from Al Rajhi, SNB, STC Pay, etc.).
- Add a receipt from the camera, Photos, Files, or the Share Sheet (images and PDFs).
- Crop, correct perspective and enhance images where practical.
- Run OCR on-device with Vision (English and Arabic text, Arabic digits) and suggest type, merchant, date, total, currency, tax and reference. For transfers it also suggests beneficiary, bank/wallet and the account's last 4 digits. OCR only fills empty fields; the user reviews and corrects every value. Always keep the original file and the recognized text (used for search).
- Transfer fields: beneficiary, bank/wallet, account last 4 digits (never the full IBAN), transfer reference.
- Notes, tags, a duplicate warning, sorting and filtering.
- One receipt can link to many products.
- View, zoom, edit, share, export and delete receipts.

### Products
- A product can exist without a receipt.
- Fields: name, brand, model, serial, category, price, currency, purchase date, merchant, photos, notes, linked receipt.
- Built-in categories: Electronics, Mobile Phones, Computers & Accessories, Home Appliances, Kitchen Appliances, Furniture, Clothing, Watches & Accessories, Vehicles & Automotive, Tools & Equipment, Other. Users can add their own.

### Warranties
- Fields: start date, duration, end date, provider, reference, document, notes.
- Duration presets: 30d, 3m, 6m, 1/2/3/5/10y, lifetime, custom. The user can also enter an exact end date.
- Status: Not registered, Active, Expiring soon, Expired, Lifetime.
- Purchase date, return deadline, warranty start and warranty end are separate fields.

### Returns
- Fields: eligibility start, return deadline, exchange deadline, refund status, notes.
- Status: Within period, Ending soon, Expired, Returned, Exchanged, Refunded.
- The deadline is entered directly or calculated from a return period the user types in. Never guess a merchant's return policy.

### Dashboard
- Counts: products, receipts, active warranties, expiring warranties.
- Recently added items, plus a list of upcoming warranty and return deadlines.
- Quick actions: add purchase, scan receipt, add product.

### Search
- Works offline across products, receipts, merchants, brands, models, serial numbers, notes and categories.
- Filters: purchase date, warranty status, category, merchant, price range, return status.

### Export & backup
- Export a receipt as PDF or image. Export all records as CSV.
- Full backup and restore of the metadata and all files, using a versioned format.

### Settings & security
- Currencies: one primary currency (default for new records) and up to 3 secondary currencies, both chosen from a searchable list of all ISO currencies. Currency pickers show primary and secondary first, plus "Other Currency…" with search.
- Date format, categories, backup/restore, About.
- Optional Face ID / Touch ID lock with a timeout.
- Use iOS file protection on stored files. Never write receipt contents to logs. No ad or tracking SDKs.

## Architecture

| Layer | Choice |
|---|---|
| UI | SwiftUI, MVVM, repository/service layer |
| Persistence | SwiftData or Core Data (decide first; the store must live in the App Group) |
| OCR | Vision; manual entry when OCR fails |
| On-device AI | Foundation Models where available; optional, the app works without it |
| Docs/images | PDFKit, Core Image |
| Targets | App + Share Extension |

### Storage: App Group container

All data goes in the App Group container (`containerURL(forSecurityApplicationGroupIdentifier:)`), not the app's own sandbox.

```
<AppGroup>/
  Library/Application Support/
    Database/        persistent store
    Receipts/        original images and PDFs
    ProductPhotos/
  Library/Caches/
    Thumbnails/      can be regenerated; left out of backups
  Inbox/             Share Extension drops files here
```

- Store paths relative to the container. Never store absolute paths or file contents in the database.
- The Share Extension (`com.mujassir.receiptvault.share`) accepts images and PDFs and writes only to `Inbox/`. The main app opens each inbox file in the review screen (with OCR) when it launches or comes to the foreground, then removes it, so the two processes never write the database at the same time.

## Data model

| Entity | Fields |
|---|---|
| Receipt | id, type (purchase/transfer), merchant, purchaseDate, amount, currency, tax, reference, beneficiary, bank, accountHint, documentPath, ocrText, notes, tags, createdAt, updatedAt |
| Product | id, name, brand, model, serial, categoryId, price, currency, purchaseDate, merchant, receiptId?, notes, createdAt, updatedAt |
| Category | id, name, isBuiltIn |
| ProductPhoto | id, productId, path, createdAt |
| Warranty | id, productId, provider, startDate, endDate?, duration, reference, documentPath?, notes |
| ReturnRecord | id, productId, eligibleFrom, returnDeadline, exchangeDeadline, status, refundAmount, notes |

- Use stable UUIDs everywhere, so records can sync in a later phase.
- `endDate` is empty for lifetime warranties.
- Status is calculated from dates, not stored, except Returned, Exchanged and Refunded, which the user sets.
- To decide before building: what happens on delete (for example, deleting a receipt that has linked products), and the day threshold for "Expiring soon" / "Ending soon".

## Acceptance criteria

- Unlimited records with no payment or account.
- Many products can link to one receipt.
- OCR suggests values for purchase receipts and bank transfer screenshots, and the user can correct every field.
- Warranty and return dates are calculated correctly and kept separate.
- Upcoming deadlines appear on the dashboard.
- A file shared from another app reaches `Inbox/` and appears in the app for review.
- Search and viewing work offline.
- Export and backup/restore work end to end.
- The app works fully without AI.
- The app never requests notification permission.

## Build order

1. Project setup, App Group, navigation
2. Data model, persistence, file storage
3. Products
4. Receipt capture and import
5. Share Extension
6. OCR and review
7. Warranties
8. Returns
9. Search
10. Dashboard
11. Export and backup
12. Security, accessibility, testing, App Store prep

## Later phases (not in v1)

- **Phase 2:** local notifications for deadlines (iOS caps an app at 64 pending, so schedule a rolling window), Arabic and RTL, advanced AI extraction, AI assistant, warranty-claim drafts, family sharing, optional CloudKit sync, repair and maintenance history.
- **Phase 3:** email receipt import, online order integration, warranty lookup, reports, insurance documents, Shortcuts/App Intents.
