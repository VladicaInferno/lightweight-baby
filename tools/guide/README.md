User guide PDFs (EN + UK).
1. `GUIDE_SHOTS=1 flutter test test/guide_shots_test.dart --update-goldens` → test/guide/{en,uk}/*.png
2. Copy test/guide to tools/guide/shots, plus assets/logo_mark.png and assets/fonts/{BebasNeue-Regular,Oswald}.ttf
3. `python3 make.py && node pdf.js` (Playwright) → guide_en.pdf, guide_uk.pdf
