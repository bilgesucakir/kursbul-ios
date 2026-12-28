# App Store Connect ayarları

Mağazada ne seçildi ve neden. Yeni bir ayar yapılınca buraya yazılır. Yapılacaklar: [yapilacaklar.md](yapilacaklar.md). Banka, vergi ve anahtar bilgileri buraya yazılmaz.

## 1. Durum

| Ayar | Durum |
|---|---|
| Ücretli uygulama sözleşmesi, banka, vergi formları | Tamam (2026-12-06) |
| Small Business Program | Başvuruldu (2026-12-06), Apple'ın cevabı bekleniyor |
| Yaş sınırı | Tamam, **18+** (2026-12-28) |
| Abonelik fiyatları ve ücretsiz ay | Sahibi değiştirdiğini söyledi (2026-12-28); fiyat sayfası henüz birlikte kontrol edilmedi |
| Abonelik açıklamaları | Metin önerildi, kaydedildiği görülmedi |
| Streamlined Purchasing | Açık; ilk sürüm onaylanmadan kapatılamıyor |
| Retention Messaging | Kullanılmıyor |
| Sunucu bildirim adresi (Production ve Sandbox) | Tamam, `https://api.kursbul.app/api/v1/store/apple/notifications` (2026-12-28'de görüldü) |
| Kategori | Tamam (sahibi kaydetti, 2026-12-28). Önerilen: Education, ikinci Sports |
| Content Rights | Tamam, **Yes** (2026-12-28): kurumların yazıları, logoları ve fotoğrafları gösteriliyor; izin kullanım koşullarındaki içerik maddesinden. Avukat görüşmesinde bu madde de sorulacak |
| App Encryption Documentation, App-Specific Shared Secret | Boş kalır; gerekmiyor |
| App Compliance | Boş kalır (2026-12-28). Çin satırları yalnızca Çin'de yayın için; tıbbi cihaz bildirimi gerekmiyor (kategori ve yaş anketi cevabı kapsam dışı). Digital Services Act: "non-trader" görünüyor, yalnızca AB için; AB'de yayınlanırsa yeniden bakılmalı, çünkü üyelik satılıyor |
| App Privacy | Sahibi 17 türü girdi (2026-12-28), son hâli birlikte kontrol edilmedi; Publish edilmedi. Gizlilik adresi: Türkçe `https://kursbul.app/yasal/aydinlatma-metni`, İngilizce `https://kursbul.app/en/legal/privacy-notice` (sahibi ikisini de ekledi, 2026-12-28) |

## 2. Abonelikler (grup "Kursbul Subscription", yalnızca Türkiye, 1 ay)

| | Başlangıç | Profesyonel |
|---|---|---|
| Ürün kimliği | `app.kursbul.starter.monthly` | `app.kursbul.pro.monthly` |
| Seviye | 2 | 1 |
| Olması gereken fiyat (KDV dahil) | 349,99 TL | 699,99 TL |
| Ücretsiz deneme (Introductory Offer, bitiş tarihi yok) | 1 ay | 1 ay |
| Açıklama (en fazla 45 karakter) | Yayında 10 kurs, 2 konum, tek yönetici | Sınırsız kurs ve konum, 10 ekip üyesi |

- Özelliklerin tamamı App Store'da değil, uygulamadaki Üyelik sayfasında karşılaştırılır; Android ve web ile aynı liste.
- Family Sharing kapalı kalır; açılırsa geri alınamaz.
- **Streamlined Purchasing** App Store'dan, uygulamaya girmeden satın aldırır. Üyelik kuruma bağlı olduğu için (`appAccountToken`) kapatılmalı. Apple bunun için `PurchaseIntent` içeren onaylı bir sürüm istiyor: ilk sürüm elle yayınlanacak şekilde gönderilir, onaydan sonra ve yayından önce iki abonelikte de kapatılır.

## 3. Yaş sınırı anketi (2026-12-28)

| Soru | Cevap | Neden |
|---|---|---|
| Parental Controls | No | |
| Age Assurance | No | Doğum tarihi yazılıyor, doğrulanmıyor |
| Unrestricted Web Access | No | |
| User-Generated Content | Yes | Kurumların kurs yazılarını ve logolarını herkes görüyor |
| Social Media | No | Akış, beğeni, paylaşım yok |
| Social Media Disabled for Users Under 13 | No | Sosyal medya özelliği yok |
| Messaging and Chat | Yes | Kullanıcı ve kurum yazışıyor |
| Shared Location | No | Konum başkasına gösterilmiyor |
| Advertising | No | Ücretli tanıtım eklenirse Yes olmalı |
| Profanity, Horror, Alcohol/Tobacco/Drugs | None | |
| Dating and Relationships | No | |
| Medical or Treatment Information | None | Tavsiye verilmiyor |
| Health or Wellness Topics | No | Tavsiye verilmiyor |
| Sexuality or Nudity (üç soru) | None | |
| Violence (üç soru) | None | |
| Guns or Other Weapons | Infrequent | Atıcılık, Okçuluk ve Eskrim branşları |
| Simulated Gambling, Contests | None | |
| Gambling, Loot Boxes | No | |

Apple 9+ hesapladı; **Override to Higher Age Rating** ile **18+** seçildi, çünkü hesap açmak için 18 yaş şartı var (API doc 03). Brezilya'da A18, Kore'de 19+ görünür. Yukarıdakiler önerilen cevaplar; tek tek görülen son ekranlar 4. adım ile sonuçtur.

## 4. App Privacy (başlandı 2026-12-28, yayınlanmadı)

"Do you collect data": **Yes**. Aşağıdakiler koddan ve API belgelerinden çıkarılan, işaretlenecek türler. Hiçbiri izleme (tracking) için kullanılmıyor. "Publish" adres girilip cevaplar kontrol edilince.

| Tür | Kursbul'da ne |
|---|---|
| Name, Email Address, Phone Number | Hesap, başvuru, veli |
| Physical Address | Kurumun konum adresi |
| Health | Boy, kilo (açık rızayla) |
| Sensitive Info | Özel destek ihtiyacı (açık rızayla) |
| Coarse Location | İl, ilçe, mahalle; yakındaki kurslar için yaklaşık 1 km'ye yuvarlanan konum |
| Emails or Text Messages | Uygulama içi mesajlar |
| Photos or Videos | Kurum logosu |
| Other User Content | Kurs yazıları, başvuru notları, duyurular, şikâyetler |
| Search History | Aramada seçilen filtreler; kimliksiz, 30 gün (API doc 12, 13. bölüm) |
| User ID, Device ID | Hesap numarası; push için Firebase kurulum numarası |
| Purchases | Üyelik; kurumun girdiği aidat ödemeleri |
| Product Interaction | Kurs görüntülenme sayıları (kimliksiz), kaydedilen kurslar, okunma bilgisi |
| Other Diagnostic Data | Firebase Messaging'in kendi bildirdiği tanı verisi |
| Other Data | Doğum tarihi, cinsiyet, sınıf, yoklama |

Her türün ayarı (önerilen):

| Tür | Amaç | Kişiye bağlı (linked) | İzleme (tracking) |
|---|---|---|---|
| Search History, Other Diagnostic Data | App Functionality, Analytics | Hayır | Hayır |
| Product Interaction | App Functionality, Analytics | Evet | Hayır |
| Coarse Location | App Functionality, Product Personalization (yakındaki yeni kurs bildirimi) | Evet | Hayır |
| Diğer 13 tür | App Functionality | Evet | Hayır |

Gizlilik metni uygulamanın içinde de var: Profilim › Aydınlatma Metni.

`PrivacyInfo.xcprivacy` bu listeyle aynı hâle getirilecek (şu an yalnızca e-posta, kullanıcı numarası, yaklaşık konum ve cihaz numarası var).
