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
- [ ] Bildirimler: satıra dokununca ilgili sayfa açılıyor mu
- [ ] Kursta ve konumda fotoğraf ekleme yok; logo Bilgiler sayfasında duruyor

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
- [ ] Profilim › Görünüm › Dil: Türkçe ve English seçince bütün yazılar hemen değişiyor mu (kurum hesabında da var)
- [ ] Profilim › Görünüm › Tema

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

**Push**
- [x] Girişten sonra telefonu kaydetme, çıkışta silme, dokununca doğru sayfayı açma
- [x] Kurum hesaplarına bildirim izni sorusu
- [ ] Sunucudan gerçek bir iPhone'a gönderimi deneme; ses ve gruplama için küçük bir API değişikliği gerekebilir
- [ ] Haftalık yeni kurs bildirimi, aramayı filtreleriyle açsın (şu an Bildirimler açılıyor)

**Sonra**
- [ ] Üyelik satın alma (StoreKit 2). Sizden: App Store Connect'te fiyatlar ve Render'da `APPLE_BUNDLE_ID`, `APPLE_PRODUCTS_*`
- [ ] Yayın: gizlilik cevapları, ekran görüntüleri, TestFlight. Sizden: son logo ve uygulama simgesi

Android'i siz öbür bilgisayarda yürütüyorsunuz; bu listede yok.
