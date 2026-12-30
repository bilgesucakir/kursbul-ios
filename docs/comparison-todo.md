# What iOS still needs after the three-app comparison

Written 2026-12-28. Every page of the website, Android and iOS was compared; the iOS code was read at `64d839b`, so line numbers are from there. The website (kursbul-vue-ui PR 98) and Android (kursbul-android PR 36) are done and merged; this is the iOS part. **Built on iOS 2026-12-30, except K098 and R13 (buying the membership).** "Now:" and the line numbers describe the app before that. Items without a comment from the owner mean: add what is missing.

- Work from the top. Tick an item (`[x]`) when it is done and note it in [STATUS.md](STATUS.md).
- "Do as the website" means: look at that page on the website or in Android first, then build it in the iOS look.
- The code was compared by reading, not on a phone. If an item is already right on the screen, tick it and say so.
- What was built on Android, with its reasons: kursbul-android `docs/STATUS.md`, "Gaps of the comparison of the three apps".

## Decisions of the owner

- **K058, K122** One pattern on all three: the first unpaid lesson as the label ("06.12.2026 dersi"), "ve 2 ders daha" under it, and the amount as the total with the price of one lesson beside it ("₺60", "3 × ₺20"). The total alone hides the lesson price, the lesson price alone hides the debt.
- **U023, U030** A tap on the pin and a "Yol tarifi" link open a maps app, on the course page and the public kurum page only, never on the finder map. Google Maps on the website and Android, Apple Maps on iOS. Changed 2026-12-29: on the website and Android only "Yol tarifi" does it, the pin does nothing; the owner will look at iOS separately.
- **U026** Course page and public kurum page can be shared: "Bağlantıyı kopyala" on the website, the phone's own share sheet on Android and iOS.
- **U050** Android as the other two: no "Ödenecek" part for per-lesson and per-term courses.
- **K037** No question before accepting an application, as on the website and Android. iOS removes its question.
- **K067** iOS follows the website and Android: the number of join requests as a sentence, the requests on the course pages.
- **K094** Nobody leaves a team by themselves. Website and Android stay; iOS removes "Ekipten ayrıl".
- **K114, U042, U051** Not needed. "Konumumu bul" is only for the search map.

## Roadmap (2026-12-30)

Owner: first close the gaps, one step after the other; buying and the test on a real phone come afterwards. A step is done when the tests pass and its pages were looked at on the simulator. **Steps 1 to 10 are done (2026-12-30); step 11 is open.**

| Step | Subject | Items |
|---|---|---|
| 1 | Wrong data and money | R7, R8, R9, H006, K017, K020, K021, K058, K122, K071, K054, K061, K063, K093 |
| 2 | Kurslar: list, page, form | K009, K010, K011, K012, K013, K016, K019, K022, K023, K024, K111 |
| 3 | Başvurular, Üyeler, invitation code, join requests | K026, K027, K028, K029, K030, K031, K033, K034, K035, K037, K038, K039, K040, K067 |
| 4 | Kurs alanı, Yoklama, Aidat | K044, K045, K048, K049, K051, K053, K062, K064, R5 |
| 5 | Öğrenciler, Malzeme | K066, K068, K069, K070, K072, K073, K074, K076, K077, K078, K079, K116, K117 |
| 6 | Kurum: home page, Bilgiler, Konumlar, Ekip, Yardım | K001, K003, K004, K006, K081, K082, K083, K084, K085, K088, K089, K091, K094, K095, K118 |
| 7 | Downloads and empty lists | R1, R10, R11, R12 |
| 8 | Mesajlar, Bildirimler, account, Kayıt ol | H010, H012, H017, H027, H032, K106, K107, K109, U053, U055, U057, R2, R3, R4 |
| 9 | User: Ara and the map | U002, U003, U006, U007, U011, U012, U015, U016, U017, R6 |
| 10 | User: course and kurum page, Başvurularım, Kurslarım | U021, U022, U024, U025, U026, U029, U032, U036, U037, U039, U040, U041, U045 |
| 11 | Buying the membership (StoreKit 2), later | K098, R13 |

## The list

- [x] **H012** (medium) Kayıt ol, legal update and application forms: the names of the texts in the tick-box sentences are the links, no separate link lines (owner 2026-12-28).
- [x] **K037** Başvuru detayı: remove the question before accepting.
- [x] **K067** Öğrenciler: no page of its own; a sentence with the number, as on the website and Android.
- [x] **K094** Ekip: remove "Ekipten ayrıl".
- [x] **U026** Kurs sayfası: ShareLink on the course page and the kurum page.
- [x] **K017** (high) Kurs formu: Alt branş seçme. Do as the website: Branch picker with sub-branches. Now: The form has no sub-branch choice; what a course already has is sent back unchanged (also when the branch is changed). `Kursbul/Features/Panel/KurumCoursePages.swift:168`
- [x] **K049** (high) Kurs › Kurs alanı: Etkinlikler: Tümü / Yaklaşan / Geçmiş. Do as the website: title row + tool row. Now: No choice on the kurum side. `Kursbul/Features/Panel/KurumCoursePages.swift:541`
- [x] **K058** (high) Aidat (menü): Ders başı kurslar in Ödenmeyenler: kaç ders, hangi günden, toplam borç. Do as the website: "06.12.2026 dersi", "ve 2 ders daha", 3 × 20 TL. Now: unpaidLessons, unpaidSince and openAmount do not exist in the code: the row shows the current period and the price of one lesson, so the debt looks smaller than it is. `Kursbul/Features/Panel/KurumCoursePages.swift:926`
- [x] **K071** (high) Öğrenci detayı: Aidat geçmişi: dönem ve İptal durumu. Do as the website: Period, day, amount, Ödendi/İptal, link to the record. Now: Only course, amount and day: a cancelled payment looks like a real one, and the period is not known. `Kursbul/Features/Panel/KurumManagePages.swift:431`
- [ ] **K098** (high) Üyelik: Uygulama içinden satın alma. Do as the Android app: Google Play purchase. Now: Not built; planned (docs/yapilacaklar.md line 135). `Kursbul/Features/Panel/PanelProviderPages.swift:182`
- [x] **U011** (high) Ara › Harita: "Konumumu bul" button on the map. Do as the website: Round button, moves the map to the person. Now: No button; only "Konumumu kullan" inside the filters moves the map, and that also changes the search. `Kursbul/Features/Search/SearchViews.swift:320; Kursbul/Features/Search/SearchFilters.swift:166`
- [x] **H006** (medium) Kayıt ol: Doğum tarihi başlangıçta boş. Do as the website: Empty. Now: Filled with a day 25 years ago, so a wrong date is easy to send. `Kursbul/Features/Auth/AuthPages.swift:28`
- [x] **H032** (medium) Destek: Destek sayfası (questions, contact). Do as the website: /destek and /en/support. Now: No page, no link (searched destek and support). `Kursbul/Features/Account/AccountHub.swift:86` iOS: opens the support page of the website in the browser.
- [x] **K001** (medium) Kurum paneli (ana sayfa): Yardım (rehber konuları) sayfası. Do as the website: Menüde "Yardım"; topics listed, guides not written yet. Now: No Yardım page or link anywhere. `Kursbul/Features/Panel/PanelPages.swift:5`
- [x] **K009** (medium) Kurslar: Boş liste: araç yok, "Kurs ekle" var. Do as the website: No tools; title, text and "Kurs ekle". Now: Search, filter and sort stay; a plain "nothing here" line without a button. `Kursbul/Features/Panel/PanelPages.swift:112`
- [x] **K010** (medium) Kurslar: Satırda: katılma isteği sayısı, son güncelleme, tür satırı, İndirimli, yönetici notu. Do as the website: All shown, counts are links. Now: Only status, "başvuru almıyor", hold and new applications; join requests, last update, type/branch, İndirimli and the hold note are missing. Shows the price, which the others do not. `Kursbul/Features/Panel/PanelPages.swift:155`
- [x] **K016** (medium) Kurs sayfası: Kurs bilgilerinin tamamını görme (malzeme, ek ücretler, para, ücretsiz deneme, sağlık raporu, uyarlamalar, refakatçi, konum adı). Do as the website: Everything is in the form tabs. Now: These fields are not on the page; they are only seen after opening "Düzenle". `Kursbul/Features/Panel/PanelDetailPages.swift:176`
- [x] **K019** (medium) Kurs formu: Hata mesajı beside the field. Do as the website: Under each field, and which tab has the mistake. Now: One pop-up message; the person must find the field (known open item, docs/yapilacaklar.md §3). `Kursbul/Features/Panel/KurumCoursePages.swift:290`
- [x] **K020** (medium) Kurs formu: Ders yeri choices follow the kurum type. Do as the website: Only the modes that fit the kurum type. Now: All modes are offered; the API may refuse one. `Kursbul/Features/Panel/KurumCoursePages.swift:177`
- [x] **K021** (medium) Kurs formu: Yeni kursta hazır gelen cevaplar. Do as the website: Type, format, place, free/paid start empty. Now: Starts as Spor, grup, kurum adresi, ücretli, malzeme yok; a wrong answer can stay unnoticed. `Kursbul/Features/Panel/KurumCoursePages.swift:73`
- [x] **K027** (medium) Kurs › Üyeler: Davet kodu: süre bitişini değiştirme. Do as the website: Date and "Süreyi kaydet". Now: The date can only be chosen when the code is made; an expired code cannot be extended. `Kursbul/Features/Panel/KurumCoursePages.swift:347`
- [x] **K029** (medium) Kurs › Üyeler: Katılma isteğinde son cevap günü, istek zamanı, veli yakınlığı. Do as the website: All shown. Now: Not shown (birth date, gender, grade, guardian name and phone are). `Kursbul/Features/Panel/KurumCoursePages.swift:410`
- [x] **K033** (medium) Başvurular: Boş liste: araç yok. Do as the website: Tools hidden. Now: Search, filter and sort stay on an empty list. `Kursbul/Features/Panel/PanelPages.swift:226`
- [x] **K035** (medium) Başvurular: Başvuranlar Excel on the page of all courses. Do as the website: Export with a course choice. Now: Only from one course page. `Kursbul/Features/Panel/KurumCoursePages.swift:61`
- [x] **K048** (medium) Kurs › Kurs alanı: Duyurular: "Görüldü / Görülmedi" filter (names changed by the owner 2026-12-29). Do as the website: has it. Now: No filter; "X / Y gördü" is shown in the row. `Kursbul/Features/Panel/KurumCoursePages.swift:521`
- [x] **K054** (medium) Kurs › Aidat: "Önceki aylardan ödenmemiş" note. Do as the website: Line under the table. Now: A student who owes earlier months looks fine in the chosen month. `Kursbul/Features/Panel/DuesEntryViews.swift:177`
- [x] **K061** (medium) Aidat (menü): Son ödenen dönem in the unpaid list. Do as the website: Column. Now: Not shown. `Kursbul/Features/Panel/KurumCoursePages.swift:925`
- [x] **K066** (medium) Öğrenciler: Satırda kaynak, uygulamada mı, Aktif/Pasif. Do as the website: Columns. Now: Only name, age and courses; a passive student looks like an active one. `Kursbul/Features/Panel/KurumManagePages.swift:72`
- [x] **K068** (medium) Yeni öğrenci: Kurs seçerken başlangıç günü ve indirimli fiyat. Do as the website: Start date and "indirimli fiyat kalsın" for each course. Now: Only a switch per course; start is today. `Kursbul/Features/Panel/KurumManagePages.swift:160`
- [x] **K073** (medium) Öğrenci detayı: Malzeme: verildiği gün, beklenen gün, geciken, Geri al. Do as the website: Open and past lists, dates, "Geciken", Geri al. Now: Only the name and numbers in one list. `Kursbul/Features/Panel/KurumManagePages.swift:434`
- [x] **K076** (medium) Malzeme: "Geciken iadeler" count and page. Do as the website: A line with the number, opens its own page. Now: Only as a choice in the Verilenler filter; no number. `Kursbul/Features/Panel/PanelListQueries.swift:86`
- [x] **K081** (medium) Kurum bilgileri: Sosyal medya bağlantıları. Do as the website: Editable. Now: Not in the form and not shown; old values are sent back. `Kursbul/Features/Panel/KurumManagePages.swift:979`
- [x] **K082** (medium) Kurum bilgileri: Kilit kişiler ekleme / düzeltme. Do as the website: Up to the limit, for kurum types that have them. Now: Shown, but cannot be changed. `Kursbul/Features/Panel/PanelProviderPages.swift:92`
- [x] **K083** (medium) Kurum bilgileri: Engellilik: "Diğer" açıklaması ve ek notlar. Do as the website: Both fields. Now: "Diğer" can be ticked but its text cannot be written; no notes field. `Kursbul/Features/Panel/KurumManagePages.swift:989`
- [x] **K084** (medium) Kurum bilgileri: Eksik bilgilerin listesi. Do as the website: Says which are missing. Now: Only how many are missing. `Kursbul/Features/Panel/PanelProviderPages.swift:20`
- [x] **K089** (medium) Konumlar: Yakın durak önerileri ("Durak öner"). Do as the website: Suggestions with distance, tick and add. Now: Stops are typed by hand (open item in docs/yapilacaklar.md §3). `Kursbul/Features/Panel/KurumManagePages.swift:1147`
- [x] **K093** (medium) Ekip: Yetki değiştirmeden önce soru. Do as the website: Question. Now: Changes at once with one tap. `Kursbul/Features/Panel/KurumManagePages.swift:1242`
- [x] **K107** (medium) Mesaj konuşması (kurum): Kursa ve başvuruya bağlantı. Do as the website: Links in the head and in the step lines. Now: No links. `Kursbul/Features/Panel/PanelThreadPage.swift:42`
- [x] **K109** (medium) Bildirimler (kurum): Hangi kurs olduğu. Do as the website: Course name is written. Now: Only the type and the status. `Kursbul/Features/Notifications/NotificationsView.swift:189`
- [x] **K111** (medium) Kurum bilgileri: Kaydetmeden çıkarken soru. Do as the website: Question. Now: Only in the course form; kurum, konum and öğrenci forms are sheets that lose the text. `Kursbul/Features/Panel/KurumManagePages.swift:942; Kursbul/Features/Panel/KurumCoursePages.swift:160`
- [x] **K118** (medium) Yardım: Konu listesi. Do as the website: Topics only, the guides are not written yet. Now: No page. `Kursbul/Features/Panel/PanelPages.swift:58`
- [x] **U002** (medium) Ara: Kaç kurs bulundu (count). Do as the website: Shown. Now: Not shown. `Kursbul/Features/Search/SearchViews.swift:143`
- [x] **U003** (medium) Ara: Seçili filtreler as chips that can be removed. Do as the website: Yes. Now: No chips; the filter page must be opened again. `Kursbul/Features/Search/SearchViews.swift:77`
- [x] **U007** (medium) Ara: İndirimde eski fiyat (üstü çizili). Do as the website: Old price struck through. Now: Only the new price: a discount cannot be seen. `Kursbul/Features/Search/SearchViews.swift:280`
- [x] **U012** (medium) Ara › Harita: Kendi konumu as a dot. Do as the website: Blue dot. Now: No dot (no UserAnnotation). `Kursbul/Features/Search/SearchViews.swift:320`
- [x] **U015** (medium) Ara › Harita: Haritadaki kurslar as a list under the map. Do as the website: List under the map. Now: Only a sheet for the pin that was tapped. `Kursbul/Features/Search/SearchViews.swift:353`
- [x] **U021** (medium) Kurs sayfası: Aylık karşılığı for other payment types. Do as the website: Shown. Now: Not shown. `Kursbul/Features/Search/SearchViews.swift:554`
- [x] **U039** (medium) Başvurum (detay): Kursa ve kuruma bağlantı. Do as the website: Links to both. Now: Plain text. `Kursbul/Features/User/UserPages.swift:102`
- [x] **U040** (medium) Başvurum (detay): Kuruma mesaj yazma. Do as the website: Always. Now: Only when a conversation exists already. `Kursbul/Features/User/UserPages.swift:183`
- [x] **U041** (medium) Başvurum (detay): Verilen cevaplar (sağlık, cinsiyet, sınıf). Do as the website: Shown. Now: Name, birth date, yakınlık, veli and notes are shown; health answers, gender and grade are not. `Kursbul/Features/User/UserPages.swift:168`
- [x] **U053** (medium) Mesaj konuşması: Kurum ve kurs bağlantısı. Do as the website: Links in the head and in the step lines. Now: No links in the head. `Kursbul/Features/User/MessagesView.swift:112`
- [x] **H010** (low) Şifremi unuttum: "Kodum var" yolu. Do as the website: Yes. Now: The code fields come only after sending a code. `Kursbul/Features/Auth/AuthPages.swift:188` iOS: decided by R3, only "Kod gönder" on the first step.
- [x] **H017** (low) Hesap bilgileri: Doğum tarihini görme. Do as the Android app: Shown. Now: Not shown. `Kursbul/Features/Account/AccountProfilePages.swift:7`
- [x] **H027** (low) Güvenlik: E-posta değiştirirken kodu tekrar gönder. Do as the website: Yes. Now: No button. `Kursbul/Features/Account/AccountSecurityPages.swift:102` iOS: only for accounts with a password; the API needs it again.
- [x] **K003** (low) Kurum paneli (ana sayfa): Plan rozeti (Başlangıç / Profesyonel) next to the kurum name. Do as the website: Badge in the side menu, opens Üyelik. Now: Only name and role; the plan is only on Üyelik. `Kursbul/Features/Panel/PanelTabView.swift:185`
- [x] **K004** (low) Kurum paneli (ana sayfa): Kurum logosu in the panel head. Do as the website: Logo picture, initials if none. Now: Always the first letters (LogoSquare gets no picture). `Kursbul/Features/Panel/PanelTabView.swift:186`
- [x] **K006** (low) Kurum paneli (ana sayfa): Yeni başvuru sayısı beside the Başvurular menu entry. Do as the website: Number beside Başvurular. Now: No number in the menu row; only the line in "bekleyenler". `Kursbul/Features/Panel/PanelTabView.swift:151`
- [x] **K011** (low) Kurslar: Plan sınırı ("yayında X / Y kurs"). Do as the website: Shown in the head. Now: Not shown on the list; only on Üyelik. `Kursbul/Features/Panel/PanelPages.swift:118`
- [x] **K012** (low) Kurs sayfası: Bölüm sırası (sekmeler). Do as the website: Tabs: Bilgiler, Program ve ücret, Takvim, Başvurular, Üyeler, Yoklama, Aidat, Kurs alanı. Now: No tabs: a list of links in another order (Düzenle, Takvim, Üyeler, Kurs alanı, Yoklama, Aidat, Başvurular, Excel), then the details. `Kursbul/Features/Panel/KurumCoursePages.swift:47`
- [x] **K013** (low) Kurs sayfası: Yeni başvuru ve katılma isteği sayısı on the tabs. Do as the website: Numbers on Başvurular and Üyeler. Now: No numbers on the links. `Kursbul/Features/Panel/KurumCoursePages.swift:51`
- [x] **K022** (low) Kurs formu: Başkası değiştirdiyse yazdıklarını geri koyma. Do as the website: "Benim yazdıklarım" list and restore. Now: Only an error text; nothing to reload or restore. `Kursbul/Features/Panel/PanelDetailPages.swift:9`
- [x] **K023** (low) Kurs formu: İndirim: yeni fiyat önizlemesi. Do as the website: Preview in the İndirim card. Now: No preview. `Kursbul/Features/Panel/KurumCoursePages.swift:227`
- [x] **K024** (low) Kurs formu: Konum yoksa "Konum ekle" yolu. Do as the website: Text and link. Now: An empty choice list without an explanation. `Kursbul/Features/Panel/KurumCoursePages.swift:179`
- [x] **K026** (low) Kurs › Üyeler: Satırda Pasif işareti ve kaynak. Do as the website: Source and status columns. Now: Only name and age. `Kursbul/Features/Panel/KurumManagePages.swift:72`
- [x] **K028** (low) Kurs › Üyeler: Davet kodu: Kopyala button. Do as the website: Button. Now: No button; the code can be selected by a long press. `Kursbul/Features/Panel/KurumCoursePages.swift:349`
- [x] **K030** (low) Kurs › Üyeler: Eşleşen öğrenci: neden eşleşti, öğrenci sayfasına bağlantı. Do as the website: Reason, link, and why one cannot be matched. Now: Only name and birth date in a choice box; those that cannot be matched are left out silently. `Kursbul/Features/Panel/KurumCoursePages.swift:423`
- [x] **K031** (low) Kurs › Üyeler: Kabul / reddet adımları. Do as the website: On the same page. Now: Opens a separate page for each request. `Kursbul/Features/Panel/KurumCoursePages.swift:374`
- [x] **K034** (low) Başvurular: Satırdan "Mesaj gönder". Do as the website: Button in each row. Now: Only inside the application. `Kursbul/Features/Panel/PanelPages.swift:249`
- [x] **K038** (low) Başvuru detayı: Kurstan çıkarmadan önce son soru. Do as the website: Question after the note. Now: The note sheet sends at once. `Kursbul/Features/Panel/PanelDetailPages.swift:484`
- [x] **K039** (low) Başvuru detayı: Süreç (zaman çizgisi). Do as the website: Timeline of every step. Now: Four dates only (gönderildi, ilk cevap, kabul, son durum). `Kursbul/Features/Panel/PanelDetailPages.swift:315`
- [x] **K040** (low) Başvuru detayı: Kursa bağlantı. Do as the website: Course name is a link. Now: Plain text. `Kursbul/Features/Panel/PanelDetailPages.swift:312`
- [x] **K044** (low) Kurs › Yoklama: Liste: Öğrenci, tarih aralığı; boşken araç yok. Do as the website: Student and date range; hidden when empty. Now: Same filters in the top menu, also when there is no yoklama yet. `Kursbul/Features/Panel/KurumCoursePages.swift:716`
- [x] **K045** (low) Kurs › Yoklama: Satırda yoklamayı alan / düzelten. Do as the website: Column "alan", and who corrected it. Now: Only inside the yoklama, and only who took it. `Kursbul/Features/Panel/KurumCoursePages.swift:707`
- [x] **K051** (low) Kurs › Kurs alanı: Arşivlenmiş kursta yazma kapalı. Do as the website: Buttons hidden, a note says why. Now: Add, edit and delete stay; the API then refuses. `Kursbul/Features/Panel/KurumCoursePages.swift:565`
- [x] **K053** (low) Kurs › Aidat: Ay görünümü. Do as the website: Table with several months side by side : dates are in the filter row. Now: One month at a time, chosen above the list. `Kursbul/Features/Panel/DuesEntryViews.swift:132`
- [x] **K062** (low) Aidat (menü): "Ödeme gir" from the page and from the row. Do as the website: Button at the top and in each row. Now: No button at the top; a row opens the student, where the payment is entered. `Kursbul/Features/Panel/KurumCoursePages.swift:923`
- [x] **K063** (low) Aidat (menü): Zamanında / geç ödendi. Do as the website: "Zamanında", "Geç" or "–". Now: Only "geç" is shown. `Kursbul/Features/Panel/KurumCoursePages.swift:947`
- [x] **K064** (low) Aidat (menü): Boşken araç yok. Do as the website: Hidden. Now: Search, filter and sort always shown. `Kursbul/Features/Panel/KurumCoursePages.swift:877`
- [x] **K069** (low) Öğrenci detayı: Öğrencinin telefonu ve e-postası, veli yakınlığı. Do as the website: In the form. Now: Only seen after "Düzenle". `Kursbul/Features/Panel/KurumManagePages.swift:229`
- [x] **K070** (low) Öğrenci detayı: Kurs kaydını bitirirken bitiş günü. Do as the website: Optional end date. Now: Ends today, no date. `Kursbul/Features/Panel/KurumManagePages.swift:251`
- [x] **K072** (low) Öğrenci detayı: Yoklama geçmişi: kurs ve tarih filter, not, sayfalar. Do as the website: Filters, notes, link to the yoklama, pages. Now: Filters; no note, no link, only the first 100. `Kursbul/Features/Panel/KurumManagePages.swift:421`
- [x] **K074** (low) Öğrenci detayı: Bölüm sırası. Do as the website: Details, Durum, Kurslar, Aidat, Yoklama, Malzeme, Sil on one page. Now: Details, Veli, Not, Kurslar, link "Geçmiş" (Yoklama, Aidat, Malzeme), Durum, Sil. `Kursbul/Features/Panel/KurumManagePages.swift:217`
- [x] **K077** (low) Malzeme: Satırdan Ver, Adet artır, Geri al. Do as the website: Three actions in each row. Now: Only on the page of the item. `Kursbul/Features/Panel/KurumManagePages.swift:526`
- [x] **K078** (low) Malzeme: Boşken araç yok. Do as the website: Hidden. Now: Search and sort stay. `Kursbul/Features/Panel/KurumManagePages.swift:491`
- [x] **K079** (low) Malzeme detayı: Silme only when it was never given out. Do as the website: Button hidden and the reason written. Now: Button always there; the API refuses with a message. `Kursbul/Features/Panel/KurumManagePages.swift:613`
- [x] **K085** (low) Kurum bilgileri: "Herkese açık sayfa" bağlantısı. Do as the website: Link in the head. Now: No link. `Kursbul/Features/Panel/PanelProviderPages.swift:44`
- [x] **K088** (low) Kurum bilgileri: Okuma ve düzenleme. Do as the website: One page that is the form. Now: A reading page, then "Düzenle" (only for the yönetici). `Kursbul/Features/Panel/PanelProviderPages.swift:45`
- [x] **K091** (low) Konumlar: Plan sınırı (X / Y konum). Do as the website: Shown. Now: Not shown. `Kursbul/Features/Panel/PanelProviderPages.swift:149`
- [x] **K095** (low) Ekip: Katılma günü, "Sen", kişi sınırı. Do as the website: All three. Now: None. `Kursbul/Features/Panel/KurumManagePages.swift:1238`
- [x] **K106** (low) Mesajlar (kurum): Boşken Sırala yok. Do as the website: Hidden. Now: Sort stays on an empty list. `Kursbul/Features/Panel/PanelPages.swift:293`
- [x] **K116** (low) Malzeme işlemleri (yeni, artır, düzelt, ver, geri al): "Yeni toplam" önizlemesi while typing. Do as the website: Shown. Now: Not shown. `Kursbul/Features/Panel/KurumManagePages.swift:746`
- [x] **K117** (low) Malzeme işlemleri (yeni, artır, düzelt, ver, geri al): Aynı adla malzeme varsa "Adet artır" yolu. Do as the website: Says it exists and links to Adet artır. Now: Only the error of the API. `Kursbul/Features/Panel/KurumManagePages.swift:546`
- [x] **K122** (low) Aidat (menü): Ödenmeyen dersin adı. Do as the website: "06.12.2026 dersi" and "ve N ders daha". Now: Nothing, see the row about per-lesson courses. `Kursbul/Features/Panel/KurumCoursePages.swift:925`
- [x] **U006** (low) Ara: Sonuç yok: "daha geniş mesafe" button. Do as the website: Yes. Now: No. `Kursbul/Features/Search/SearchViews.swift:147`
- [x] **U016** (low) Ara › Harita: "Online kurslar haritada yok" note. Do as the website: Shown. Now: Not shown. `Kursbul/Features/Search/SearchViews.swift:350`
- [x] **U022** (low) Kurs sayfası: Sabit Başvur bar at the bottom. Do as the website: Yes, on narrow screens. Now: No, Başvur only in the head. `Kursbul/Features/Search/SearchViews.swift:452`
- [x] **U024** (low) Kurs sayfası: Haritayı büyütme / hareket ettirme. Do as the website: The map itself. Now: Still picture; only Apple Maps. `Kursbul/Features/Search/PlacePieces.swift:109`
- [x] **U025** (low) Kurs sayfası: Şikayet et: who can use it. Do as the website: Every verified account. Now: Only user accounts, not a kurum manager; no "x karakter kaldı". `Kursbul/Features/Search/SearchViews.swift:531; Kursbul/Features/Search/SearchViews.swift:748`
- [x] **U029** (low) Kurum sayfası (herkese açık): Kurs listesi: long lists. Do as the website: Pages. Now: All at once, only what the API sends; no note that more exist. `Kursbul/Features/Search/SearchViews.swift:666`
- [x] **U032** (low) Kaydettiklerim: Geri al after removing. Do as the website: Yes. Now: No. `Kursbul/Features/Search/SearchViews.swift:684`
- [x] **U036** (low) Başvurularım: Boşken araç yok. Do as the website: Hidden. Now: Search stays on an empty list. `Kursbul/Features/User/UserPages.swift:9`
- [x] **U037** (low) Başvurularım: "Başvuru nasıl ilerler" card. Do as the website: Yes. Now: No. `Kursbul/Features/User/UserPages.swift:9`
- [x] **U045** (low) Kurslarım: Bilgi card (how a course gets here). Do as the website: Yes. Now: No. `Kursbul/Features/User/UserPages.swift:217`
- [x] **U055** (low) Yeni mesaj: Kime ve hangi kurs için; kalan karakter. Do as the website: Shown. Now: Only the text box and Gönder. `Kursbul/Features/User/MessagesView.swift:333`
- [x] **U057** (low) Bildirimler: Boşken araç yok. Do as the website: Hidden. Now: Always visible. `Kursbul/Features/Notifications/NotificationsView.swift:68`
- [x] **U017** Kurs bulmama yardım et, nothing found: check that the removable answers are small chips side by side on one line, not stacked wide buttons (owner 2026-12-28).

## Added after the owner's review of the website and Android (2026-12-29)

- [x] **R1** İstatistikler: the button is "PDF indir" (en "Download PDF"), not "PDF rapor".
- [x] **R2** Bildirim ayarları, new courses: "Yeni kurs varsa haftada bir telefonunuzdaki Kursbul uygulamasına gelir. Branşları İlgi alanları sayfasından seçin." The day is not named.
- [x] **R3** Şifremi unuttum: only "Kod gönder" on the first step, no way to the new password before a code is sent.
- [x] **R4** Hesap bilgileri, İlgilendiğiniz konum: the explanation is under İl, and under İlçe once an il is chosen; never between the title and the field.
- [x] **R5** Ödeme details: a cross at the top right closes it, no "Kapat" button at the bottom. iOS: the payment is a page with the system back button, so there is nothing to change.
- [x] **R6** Konumumu kullan (finder, filters, map): show "Konumunuz bulunuyor…" while the phone looks, and "Telefonunuzun konumu kapalı. Açıp yeniden deneyin." when location is off. On Android it seemed dead on a real phone.
- [x] **R7** Create a kurum with only a name and a phone, then open Bilgiler: the API sends empty fields as null (`socialLinks` too). Android could not read that and stayed on the create page; after `ALREADY_PROVIDER_MEMBER` it must open the kurum.
- [x] **R8** Bildirim ayarları: "İlgilendiğim branşlarda yeni kurslar" is on by default (a missing switch means on).
- [x] **R9** Number fields: price and fixed discount more than 0, at most 1.000.000 TL, two decimals, each with its own message ("Tutar en çok 1.000.000 TL olabilir.", "Virgülden sonra en çok 2 basamak yazın."; never "kuruş hanesi"); instructor count 1 to 200; capacity 1 to 100.000; Yaklaşık maliyet stays free text but a number in it is checked; quantities are whole numbers up to 1.000.000. Same rules as Android `CourseForm.kt`, `DuesRules.kt`, `EquipmentRules.kt`.
- [x] **R10** An empty list shows its add button once (above), no second one in the empty text.
- [x] **R11** Excel and PDF buttons are off when there is surely nothing to download: applications, yoklama (course: its list; kurum: `GET /providers/{id}/attendance/count`), aidat (`dues/records` with size 1, no filters), malzeme, istatistikler (no published course). A failed check leaves the button on. A lost connection says so.
- [x] **R12** The warning over a download: "Dosyada hassas bilgiler olabilir (öğrenci isimleri, notlar ve benzeri). …"; applications: "(başvuranların isimleri, telefonları ve benzeri)". Never "var": the file may not have them.
- [ ] **R13** One membership on every device (with StoreKit 2, roadmap phase 8). It belongs to the kurum, not to the phone or the store: send the kurum id as `appAccountToken`. (a) Read `GET /providers/{id}/membership` again whenever the app comes to the front, for the panel and for Üyelik; a failed read keeps what was known. (b) Before the App Store payment sheet opens, ask the same address; if a membership runs now (for example from Google Play) or the answer does not come, do not open it. Text: "Üyeliğiniz bu arada değişmiş. Ödeme alınmadı; sayfada güncel üyeliğiniz görünüyor." (c) A running Google Play membership is shown without buy buttons, with a line that it is changed in the Android app. (d) Sharing is by kurum, never by "restore purchases" alone. Test: buy on one platform, open the other.
