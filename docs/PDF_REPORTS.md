# Arabic PDF Reports

The Flutter reports screen can export the currently loaded violations or field-task rows to PDF.

## Implementation
- PDF generation is local in the mobile app using the `pdf` package.
- Amiri regular and bold fonts are bundled under `apps/mobile/assets/fonts/` to avoid runtime font downloads.
- Layout: A4 landscape, right-to-left document direction, Arabic title and metadata, tabular report rows, and page numbering.
- The generated PDF is saved in the application documents directory and shared using the Android native share sheet.

## Data and permissions
- PDF uses only rows already returned by the protected reports read API. It does not fetch additional records or bypass `reports.read`.
- XLSX remains a server-side export requiring `reports.export`.
- If the API indicates truncation, the PDF prints a warning that the displayed result is limited to 10,000 rows.
- The PDF reflects the current report screen's selected date and status filters.

## Validation still required
Run from `apps/mobile` on a machine with Flutter installed:

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

Then visually inspect an Arabic PDF on Android, especially mixed Arabic/Latin identifiers, numbers, page breaks, and long descriptions. Do not deploy until this validation is complete.
