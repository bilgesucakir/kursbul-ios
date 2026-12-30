# Yapılacaklar (iOS)

Kimin neyi yapacağı. Biten satır işaretlenir. Güncelleme: 2026-12-30. Aşamaların ayrıntısı: [roadmap.md](roadmap.md).

## Sıra (sahibi, 2026-12-30)

1. [x] iOS'un web ve Android'e göre eksikleri ([comparison-todo.md](comparison-todo.md))
2. Üyelik satın alma, telefona yükleme ve telefonda deneme
3. İki hesapla iki taraflı deneme (kurum ve kullanıcı)
4. Sahibi üç uygulamayı kendisi karşılaştırır
5. Ödemenin son kontrolü, vergi muafiyeti
6. Yayın: App Review Information (deneme hesapları, notlar) ve mağaza gönderimi

Ayrı: aylık maliyet tablosu (veritabanı Neon, mail Brevo, sunucu Render, mağaza ücretleri; güncel fiyatlarla); vergi muafiyeti (sahibi bakacak); özel yükleniyor göstergesi (sonra).

## Unutulmasın (şimdi yapılmıyor)

**App Store Connect**
- [ ] App Privacy: cevaplara son kez bakıp **Publish**
- [ ] App Review Information: iki deneme hesabı (kurum ve kullanıcı), iletişim bilgileri, notlar; "Manually release this version"
- [ ] Satın almayı denemek için sandbox deneme hesabı (sahibi açacak)
- [ ] Abonelik açıklamaları iki dilde de tamam mı
- [ ] Ekran görüntüleri (iki dilde), uygulama simgesi, build
- [ ] Projedeki sürüm numarası 1.0.0 olsun

**Google Play Console** (uygulama bilgileri hiç doldurulmadı, 2026-12-28; App Store'daki gibi adım adım, metinler ve cevaplar oradan)
- [ ] Mağaza sayfası, Türkçe ve İngilizce: ad, kısa ve uzun açıklama
- [ ] Görseller: simge, öne çıkan görsel, telefon ekran görüntüleri
- [ ] Data safety formu (App Privacy cevaplarıyla aynı), gizlilik adresi, hesap silme adresi
- [ ] Yaş sınırı anketi, hedef kitle, reklam yok beyanı, sağlık beyanı
- [ ] İnceleme için giriş bilgileri (App access), iletişim bilgileri, kategori, ülke
- [ ] Abonelikler: iki plan, fiyatlar, ilk ay ücretsiz
- [ ] Yayından önce kapalı test şartı bu hesap için var mı, bak

**Maliyet ve vergi**
- [ ] Aylık maliyet tablosu, güncel fiyatlarla: Neon (veritabanı), Brevo (mail), Render (sunucu), Cloudflare, Apple ve Google ücretleri ve komisyonları
- [ ] Vergi muafiyeti (sahibi bakacak)

**Hukuk ve API**
- [ ] Aydınlatma metninde yoklama ve aidat geçmiyor; avukata sorulacak
- [ ] API kurum üyelerinin işlem geçmişini okumasına izin veriyor; sahibi yalnızca yöneticinin (admin) görmesini istiyor

**Uygulama ve site**
- [ ] Özel yükleniyor göstergesi
- [ ] Erişilebilirlik: Hareketi Azalt açıkken geçişleri kapat, açık temada en soluk yazıyı koyulaştır, büyük yazı ve VoiceOver ile dene
- [ ] Sitede Kurumlar için sayfasının ayrı bir İngilizce adresi olsun mu (sahibi karar verecek)

## 1. Sizin kontrol edecekleriniz

iPhone 17 simülatörü canlı veriye bağlı: kaydettiğiniz, gönderdiğiniz ve sildiğiniz her şey gerçektir.

**Kurum hesabıyla (son yapılanlar, pull request 10)**
- [ ] Kurum Paneli › Aidat › Ödenmeyenler: bir öğrenciye dokunun, birkaç ay seçin, "Ödeme gir"
- [ ] Kurs › Aidat: birkaç öğrenci seçin; her birinin tutarı, tarihi ve notu ayrı mı
- [ ] Yıllık bir kursta her öğrencinin kendi 12 ayı görünüyor mu
- [ ] Tek seferlik kurs › Aidat › Ödeme tarihleri
- [ ] Bilgiler › Düzenle: çalışma saatleri
- [ ] Konumlar: "Haritada işaretle", "Adresi haritada bul", "Pini taşı"
- [ ] Malzeme: Öğrenciye ver, Kursa ver, Geri al, Adet artır, Düzeltme yap
- [ ] Bildirimler: satıra dokununca ilgili sayfa açılıyor mu
- [ ] Kursta ve konumda fotoğraf ekleme yok; logo Bilgiler sayfasında duruyor

**Kurum hesabıyla (30 Aralık'ta yapılanlar)**
- [ ] Bilgiler: hepsi tek sayfada; sosyal medya, kilit kişiler, "Diğer" açıklaması; kaydetmeden çıkarken soru
- [ ] Konumlar: "Durak öner", seçip ekleme
- [ ] Kurs formu: alt branş, boş başlayan sorular, hatanın alanın yanında çıkması, yeni fiyat
- [ ] Aidat › Ödenmeyenler: ders başı kursta "… dersi", "ve 2 ders daha" ve toplam borç
- [ ] Öğrenci: aidat, yoklama ve malzeme geçmişi; kursu bitirirken bitiş günü
- [ ] Malzeme: satırdaki menü, "Yeni toplam", geciken iadeler
- [ ] Ekip: yetki değiştirmeden önce soru
- [ ] Yardım sayfası; konuşmada kursa ve başvuruya bağlantı

**Kurum hesabıyla (28 Aralık'ta yapılanlar)**
- [ ] Kurs › Yoklama › Yoklama al: ders seçme, "Programda olmayan ders", öğrenciye not; kayıtlı yoklamada "Dersi değiştir"
- [ ] Yoklamayı indir ve Aidatları indir (Öğrenciler, Aidat ve kurs sayfaları)
- [ ] Kursu düzenle: bir şey değiştirip geri tuşu; kurs türünü değiştirince alanlar
- [ ] Öğrenci › Kaydı düzenle: kişisel ücret, ilk aidat dönemi
- [ ] Katılım isteği: indirimli bir kursta "İndirimli fiyat bu öğrenciye kalsın"
- [ ] Üyelik; Başlangıç planında ve çalışan hesabında menüde eksilen sayfalar

**Kurum hesabıyla (daha önce yapılanlar)**
- [ ] Kurs › Takvim
- [ ] İstatistikler
- [ ] Kurslar, Öğrenciler, Başvurular, Mesajlar: arama, filtre, sıralama

**Kullanıcı hesabıyla**
- [ ] Ara: filtreler, sıralama, harita, "Ne arayacağınızı bilmiyor musunuz?"
- [ ] Harita: "Konumumu bul", haritadaki kurslar listesi
- [ ] Kurs ve kurum sayfası: Paylaş, "Yol tarifi", büyük harita, alttaki Başvur, Şikayet et
- [ ] Kaydettiklerim: kalbi kaldırıp "Geri al"
- [ ] Başvur (adım adım), Başvurularım › Süreç
- [ ] Kurslarım: Program, Yoklama, Aidat; "Davet kodu ile katıl"
- [ ] Mesajlar, Bildirimler
- [ ] Profilim › Bildirim ayarları: "İlgilendiğim branşlarda yeni kurslar"
- [ ] Profilim › Görünüm › Dil: Türkçe ve English seçince bütün yazılar hemen değişiyor mu (kurum hesabında da var)
- [ ] Profilim › Görünüm › Tema
- [ ] Profilim › Aydınlatma Metni ve Kullanım Koşulları açılıyor mu (kurum hesabında da var)

**Gerçek iPhone'da**
- [ ] Apple ve Google ile giriş
- [ ] Konum ve bildirim izni soruları
- [ ] Uygulama kapalıyken gelen bildirim; dokununca açılan sayfa

## 2. Push bildirimi için sizin yapacaklarınız

- [x] Apple: Push Notifications açık, anahtar oluşturuldu
- [x] Firebase: iOS uygulaması eklendi, anahtar development ve production için yüklendi
- [x] `GoogleService-Info.plist` yerinde (git'e girmez)
- [x] Firebase Messaging paketine onay (istatistik kapalı)
- [ ] `.p8` dosyasını şifre yöneticinizde saklayın; sohbete, depoya ya da Render'a koymayın

## 2b. Mağaza ve ödeme hesapları

App Store Connect'te seçilen her şey: [app-store-setup.md](app-store-setup.md).

- [x] Apple: yaş sınırı 18+ (2026-12-28)
- [x] Google Play: banka hesabı eklendi ve doğrulandı, ABD vergi bilgileri onaylandı (2026-12-28)
- [x] Apple: ücretli uygulama sözleşmesi, banka hesabı ve vergi formları (2026-12-06)
- [ ] Apple: Small Business Program başvurusunun sonucu (2026-12-06'da başvuruldu; onaylanırsa ilk yıl komisyon %30 yerine %15)
- [x] Apple: abonelik fiyatları 349,99 ve 699,99 TL, ikisinde de ilk ay ücretsiz (2026-12-28'de görüldü)
- [ ] Apple: satın almayı denerken Render'da `APPLE_ENVIRONMENTS` değeri `Production,Sandbox` olsun
- [ ] Apple: ilk sürüm onaylanınca, **yayına almadan önce** iki abonelikte de Streamlined Purchasing'i kapatın (Apple daha önce izin vermiyor). Sürümü elle yayınlanacak şekilde gönderin

Banka bilgileri buraya yazılmaz.

## 3. Claude'un yapacakları

**Kurum tarafı**
- [x] Kurs formunda Uyarlamalar ve Refakatçi her zaman görünsün (şu an gizliyken eski değer gönderiliyor)
- [x] Katılma isteğini kabul ederken indirimli fiyatı koruma seçeneği
- [x] Sayfaları üyeliğe ve role göre gizleme
- [x] Daha çok hata metni (hata penceresinde)
- [x] Hata metni alanın yanında
- [x] Kurs formundan kaydetmeden çıkarken uyarı
- [x] Öğrencinin kurs kaydını düzenleme
- [x] Bütün kurslar için yoklama Excel'i
- [x] Konumlarda yakın durak önerileri: web ve Android gibi OpenStreetMap'ten (sahibi, 28 Aralık 2026)
- [x] Üç uygulama karşılaştırmasının iOS maddeleri; satın alma (K098, R13) hariç
- [x] Yoklama akışı web'deki gibi
- [x] Üyelik sayfası: plan adı, ücretsiz ay, karşılaştırma

**Push**
- [x] Girişten sonra telefonu kaydetme, çıkışta silme, dokununca doğru sayfayı açma
- [x] Kurum hesaplarına bildirim izni sorusu
- [ ] Sunucudan gerçek bir iPhone'a gönderimi deneme; ses ve gruplama için küçük bir API değişikliği gerekebilir
- [x] Bildirim ayarlarına haftalık yeni kurs bildiriminin anahtarı (`NEW_COURSE_MATCH`, açık gelir)
- [x] Haftalık yeni kurs bildirimi, aramayı filtreleriyle açıyor (gerçek bildirimle denenmedi)

**Sonra**
- [ ] Üyelik satın alma (StoreKit 2). İçinde `PurchaseIntent` de olmalı; App Store'dan başlayan satın alma uygulamada, kurum belli olunca tamamlanır. Sizden: bölüm 2b'deki Apple satırları
- [ ] `PrivacyInfo.xcprivacy` dosyasını App Privacy cevaplarıyla aynı yap ([app-store-setup.md](app-store-setup.md) bölüm 4)
- [ ] Uygulamalar yayınlanınca sitede ana sayfadaki mağaza düğmelerine adresleri ekle (web `src/constants.ts`: `APP_STORE_URL`, `GOOGLE_PLAY_URL`)
- [ ] Sitenin tanıtım bölümüne (ana sayfadaki uygulamalar kartı) üç görüntü koy: bilgisayar içinde web sitesi, iPhone içinde iOS uygulaması, Android telefon içinde Android uygulaması. Uygulamalar bitince, gerçek kişi bilgisi olmadan (sahibi, 28 Aralık 2026)
- [ ] Yayın: gizlilik cevapları, ekran görüntüleri, TestFlight. Sizden: son logo ve uygulama simgesi

Android'i siz öbür bilgisayarda yürütüyorsunuz; bu listede yok.
