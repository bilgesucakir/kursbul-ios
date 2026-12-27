# Yapılacaklar (iOS)

Kimin neyi yapacağı. Biten satır işaretlenir. Güncelleme: 2026-12-27. Aşamaların ayrıntısı: [roadmap.md](roadmap.md).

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

**Kurum hesabıyla (daha önce yapılanlar)**
- [ ] Kurs › Takvim
- [ ] İstatistikler
- [ ] Kurslar, Öğrenciler, Başvurular, Mesajlar: arama, filtre, sıralama

**Kullanıcı hesabıyla**
- [ ] Ara: filtreler, sıralama, harita, "Ne arayacağınızı bilmiyor musunuz?"
- [ ] Kurs ve kurum sayfası
- [ ] Başvur (adım adım), Başvurularım › Süreç
- [ ] Kurslarım: Program, Yoklama, Aidat; "Davet kodu ile katıl"
- [ ] Mesajlar, Bildirimler
- [ ] Profilim: Görünüm (tema, dil)

**Gerçek iPhone'da**
- [ ] Apple ve Google ile giriş
- [ ] Konum ve bildirim izni soruları

## 2. Push bildirimi için sizin yapacaklarınız

Android'de yapılanların çoğu ortak: Firebase projesi ve Render'daki `FIREBASE_SERVICE_ACCOUNT_JSON` hazır, onlara dokunmayın.

- [ ] **Apple, uygulama kimliği:** developer.apple.com › Account › Certificates, Identifiers & Profiles › Identifiers › `com.kursbul.app` › **Push Notifications** işaretli olsun › Save
- [ ] **Apple, anahtar:** aynı yerde Keys › + › ad "Kursbul Push" › **Apple Push Notifications service (APNs)** › Configure: tür **Team Scoped**; ortam olarak hem Sandbox hem Production. İkisi birlikte seçilemiyorsa her biri için ayrı anahtar açın. `.p8` dosyası **yalnızca bir kez** iner. Key ID'yi ve Team ID'yi not edin. Apple ile giriş için olan eski anahtara dokunmayın
- [ ] **Firebase, uygulama:** console.firebase.google.com › proje `kursbul-25686` › Project settings › Your apps › Add app › iOS › bundle id `com.kursbul.app`, ad "Kursbul iOS" › `GoogleService-Info.plist` dosyasını indirin. Sihirbazın kod adımlarını atlayın
- [ ] **Firebase, anahtar:** Project settings › Cloud Messaging › Kursbul iOS › APNs authentication key: development için Sandbox, production için Production anahtarını Key ID ve Team ID ile yükleyin (tek anahtar ikisini kapsıyorsa iki yere de onu)
- [ ] `GoogleService-Info.plist` dosyasını `kursbul-swift/Kursbul/` klasörüne koyun (git'e girmez)
- [ ] `.p8` dosyasını şifre yöneticinizde saklayın; sohbete, depoya ya da Render'a koymayın
- [ ] **Onay:** uygulamaya Firebase Messaging paketini ekleme izni (ilk dış paket; önce güvenlik kayıtlarına bakılır)

## 3. Claude'un yapacakları

**Kurum tarafı**
- [ ] Kurs formunda Uyarlamalar ve Refakatçi her zaman görünsün (şu an gizliyken eski değer gönderiliyor)
- [ ] Katılma isteğini kabul ederken indirimli fiyatı koruma seçeneği
- [ ] Sayfaları üyeliğe ve role göre gizleme
- [ ] Daha çok hata metni, mümkünse alanın yanında
- [ ] Kurs formundan kaydetmeden çıkarken uyarı
- [ ] Öğrencinin kurs kaydını düzenleme
- [ ] Bütün kurslar için yoklama Excel'i
- [ ] Konumlarda yakın durak önerileri
- [ ] Yoklama akışı web'deki gibi
- [ ] Üyelik sayfası: plan adı, ücretsiz ay, karşılaştırma

**Push** (2. bölüm bitince)
- [ ] Girişten sonra telefonu kaydetme, çıkışta silme, dokununca doğru sayfayı açma
- [ ] Kurum hesaplarına bildirim izni sorusu (şu an yalnızca kullanıcıya soruluyor)
- [ ] Sunucunun iOS'a gönderimini deneme; ses ve gruplama için küçük bir API değişikliği gerekebilir

**Sonra**
- [ ] Üyelik satın alma (StoreKit 2). Sizden: App Store Connect'te fiyatlar ve Render'da `APPLE_BUNDLE_ID`, `APPLE_PRODUCTS_*`
- [ ] Yayın: gizlilik cevapları, ekran görüntüleri, TestFlight. Sizden: son logo ve uygulama simgesi

Android'i siz öbür bilgisayarda yürütüyorsunuz; bu listede yok.
