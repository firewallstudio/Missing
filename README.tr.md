<div align="center">

<img src="design/AppIcon1024.png" alt="Missing uygulama simgesi" width="128">

# Missing

**macOS'un atladığı gündelik özellikler, menü çubuğunda tek bir uygulamada. Sadece istediklerini açarsın.**

[**İndir**](https://github.com/firewallstudio/Missing/releases/latest) · [Kurulum](#kurulum-ve-güncelleme) · [Kısayollar](#kısayollar) · [Özellik öner](https://github.com/firewallstudio/Missing/issues/new?template=feature_request.yml) · [**English**](README.md)

<img src="docs/images/tr/hero.gif" alt="Animasyon: ⌘Tab ile pencereler arasında geçiş, ⌘⇧ ile sesin kulaklığa geçmesi, ⌘< ile ekranı bölme, Finder'da ⌘Space ile dosya arama, Dosyalar'da Space ile fotoğraf önizleme ve ⌘⇧< ile Mac'i uyanık tutma" width="800">

</div>

Terminal'de tek adımda kur:

```bash
curl -fsSL https://raw.githubusercontent.com/firewallstudio/Missing/main/install.sh | bash
```

Missing, çoğu zaman ayrı bir uygulama kurarak çözülen işleri bir araya getirir: pencereleri gösteren bir ⌘Tab, ses çıkışı için tek tuş, ekranı bölme, Finder'da dosya arama, B-roll video da kurgulayan kendi dosya penceresi, ekolayzır, monitörün sesi için ses tuşları, harici monitör denetimi, mouse ayarları, uyanık tutma ve bir temizleyici. Her birinin kendi düğmesi var. Kapalı bıraktığın özellik hiçbir şey göstermez, izin istemez, çalışmaz.

## İçindekiler

- [Pencereler](#pencereler)
- [Ses](#ses)
- [Ekran](#ekran)
- [Dosyalar](#dosyalar)
- [B-roll videolar](#b-roll-videolar)
- [Finder ve Dock](#finder-ve-dock)
- [Mouse](#mouse)
- [Sistem](#sistem)
- [Menü çubuğu paneli](#menü-çubuğu-paneli)
- [Kullanmadığını kapat](#kullanmadığını-kapat)
- [Kısayollar](#kısayollar)
- [Ayarları başka bir Mac'e taşı](#ayarları-başka-bir-mace-taşı)
- [Gizlilik ve izinler](#gizlilik-ve-izinler)
- [Kurulum ve güncelleme](#kurulum-ve-güncelleme)
- [Kaynaktan derleme](#kaynaktan-derleme)
- [Üçüncü taraf yazılımlar](#üçüncü-taraf-yazılımlar)
- [Lisans](#lisans)

## Pencereler

<div align="center"><img src="docs/images/tr/windows.gif" alt="Animasyon: canlı pencere önizlemeli ⌥Tab, panelde W ile seçili pencerenin kapanması ve ekranın üstündeki bölme çubuğuna sürüklenen bir pencere" width="640"></div>

**⌘Tab değiştirici.** ⌘ basılıyken Tab'a bas: her uygulama için değil, her pencere için bir kart çıkar. ⌘'yi bırakınca o pencereye geçersin. Panel açıkken:

- **⇧Tab** geri gider, oklar gezer, **Esc** vazgeçer.
- **W** seçili pencereyi kapatır, **M** Dock'a küçültür, **H** uygulamasını gizler, **Q** uygulamadan çıkar.
- **S** seçili uygulamaya sıradaki ses cihazını atar; o uygulamanın sesi artık oraya gider.
- **A** sadece bir uygulamanın pencerelerini gösterir; her basışta sonraki uygulamaya geçer.
- Bir dosyayı karta bırakınca o pencereye gider. Finder ya da Dosyalar penceresiyse dosya o klasöre taşınır.

Kapatınca macOS'un kendi ⌘Tab'ı geri gelir.

**⌥Tab önizlemeli değiştirici.** Aynısı, pencerelerin canlı önizlemeleriyle ve kendi ayarlarıyla.

Bu ikisinin altında, **Ayarlar › Özellikler**'de:

- **Gruplu görünüm:** paneli Tarayıcılar, Projeler, Uygulamalar ve Klasörler diye ayırır.
- **Pencereleri her zaman bul:** diğer masaüstlerindeki ve tam ekrandaki pencereleri de listeler.
- **Tarayıcı profilleri:** tarayıcı kartlarındaki rozet, pencerenin hangi profile ait olduğunu gösterir.

**Ekranı böl (⌘<).** Bir düzen seç, sonra pencereleri tek tek yerleştir ya da bölmeleri o ekranda en son kullandığın pencerelerle Missing doldursun.

**Bölme çubuğu.** Kendi düğmesi var, ⌘< kapalıyken de çalışır. Pencereyi başlığından tutup ekranın üstüne sürükle: düzenlerin olduğu küçük bir çıkıntı açılır, pencere bıraktığın bölmeye yerleşir. Çentikli MacBook'larda çubuk çentiğin çevresinde açılır; en çok kullandığın iki düzen çentiğin hemen altında durur.

## Ses

<div align="center"><img src="docs/images/tr/eq.gif" alt="Animasyon: Ayarlar › Ses. Çıkış Hoparlör A'dan Kulaklık B'ye ve Ekran Sesi C'ye geçerken ekolayzır ve ses dengeleyici her cihazın kendi ayarını gösterir" width="820"></div>

**Ses cihazı kısayolu.** **⌘** basılıyken **⇧**'ye dokun: sıradaki çıkış cihazına geçer (ya da **⌘⇪**, Ayarlar › Ses'te seçilir). Kısayol ya sıradaki cihaza geçer ya da bir liste gösterir. Aynı sayfadaki **Ses cihazları**'nda her cihaz için iki sütun var: **⌘⇧ döngüsü** (kısayolun hangi cihazlar arasında geçeceği) ve **Listede** (o listede hangi cihazların, ya da hepsinin, görüneceği). Menü çubuğu panelindeki cihazlar [Ayarlar › Menü Çubuğu](#menü-çubuğu-paneli)'ndan seçilir.

**Uygulamaya göre ses cihazı.** Bir uygulamaya kendi çıkışını ver: o uygulama öne gelince ses oraya geçer. ⌘Tab panelinde **S** ile de atayabilirsin.

**Ekolayzır.** Sistemin bütün sesi için 32 Hz ile 16 kHz arasında on bant (her biri ±12 dB), ön kazanç ve Düz, Bas, Tiz, Konuşma, Gece ön ayarları. Her çıkış cihazı kendi ayarını saklar: kulaklığı takınca onun eğrisi, hoparlöre geçince hoparlörünki geri gelir. Bir düğmeyle başka bir cihazın ayarını kopyalarsın.

**Ses dengeleyici.** Kısık sesi açar, yüksek sesi kısar; her şey seçtiğin hedef seviyede çalar. Sessiz anlarda ve cümle aralarında ses açılmaz, ani yüksek sesler taşmadan kısılır. Bu ayar da her çıkış cihazı için ayrı tutulur.

**Ses düzeyi.** Duyduğun çıkış için bir kaydırıcı ve sessiz düğmesi, menü çubuğu panelinde ses cihazlarının altında. Cihazın kendi ses düzeyiyle çalışır; ses harici bir monitörden çıkıyorsa DDC/CI ile monitörün sesini değiştirir. İkisi de mümkün değilse satır görünmez.

**Ses tuşlarıyla monitör sesi.** Ses HDMI ya da DisplayPort ile bir monitörden çıkarken macOS'ta ses düzeyi yoktur, ses tuşları bir şey yapmaz. O durumda, sadece o durumda, tuşları Missing alır: monitörün kendi sesini 16 adımda değiştirir (**⌥⇧** ile dörtte bir adım), sessiz tuşu düzeyi hatırlar ve küçük bir gösterge monitörün adını ve düzeyini gösterir. Başka her durumda tuşlar eskisi gibi çalışır. Harici monitörlerle birlikte kapanır.

<div align="center"><img src="docs/images/tr/volume-hud.png" alt="Ses göstergesi: hoparlör simgesi, Monitör A ve on altı parçalı, dokuzu dolu bir çubuk" width="334"></div>

Ekolayzır ve ses dengeleyici **macOS 14.2 ya da sonrasını** ister. macOS'un kendi ses yolunu kullanırlar, sürücü kurmak gerekmez. İlk seferde macOS ses kaydı izni sorar; hiçbir şey kaydedilmez.

## Ekran

<div align="center"><img src="docs/images/tr/screen.gif" alt="Animasyon: ⌘⇧4 ile alan seçimi, ⌘⇧5 ile ekran kaydı ve ⌘⇧6 ile kendiliğinden kayan sayfanın görüntüsü" width="640"></div>

**Ekran görüntüsü ve kayıt**

| Kısayol | Ne yapar |
|---|---|
| ⌘⇧3 | Farenin olduğu monitörün görüntüsünü alır |
| ⌘⇧4 | Bir alanın görüntüsünü alır; **Space** ile pencere seçimine geçilir |
| ⌘⇧5 | Çekim paletini açar, MP4 (H.264) kaydeder; tekrar basınca durur |
| ⌘⇧6 | Kaydırmalı görüntü: alanı seç, sayfa kendiliğinden kayar ve uzun tek bir görüntü olur; **Esc** bitirir |

⌘⇧5 paletiyle sadece bir pencerenin görüntüsünü ya da kaydını da alabilirsin. Pencere görüntülerinin kendi kayıt klasörü var.

**Harici monitörler**

<div align="center"><img src="docs/images/tr/monitor.png" alt="Ayarlar › Ekran › Harici monitörler: parlaklık ve ses kaydırıcılı Monitör A, birinde Bu Mac etiketi olan girişleri, Dene düğmeleri, Giriş ekle ve açık Başka girişteyken kapalı say düğmesi" width="577"></div>

- Menü çubuğu panelinde DDC/CI ile **parlaklık ve ses** kaydırıcıları. Ses kaydırıcısı her monitör için **Otomatik**, **Hep göster** ya da **Gösterme** olarak ayarlanır. Ses monitörden çıkarken klavyenin ses tuşları da monitörün sesini değiştirir (bkz. [Ses](#ses)).
- Girişi menü çubuğundan **değiştir**. Ayarlar › Ekran'da bir kez **Girişleri tanımla**'ya bas: Mac, monitöre hangi girişleri olduğunu ve şu an hangisinde olduğunu sorar. Her monitör modeli ve seri numarasıyla hatırlanır; çıkarıp takınca her şey yerinde durur.
- Hiç kullanmadığın girişleri **kaldır**, monitörün bildirmediği bir girişi (örneğin USB-C) **ekle**. Girişlere ad ver, birini **Dene** ile sına. Bazı LG ve Samsung monitörler **Başka yöntemle dene** ister.
- Mac'in bağlı olduğu giriş **Bu Mac** etiketini taşır. Monitör başka bir girişi gösterirken Mac'e bağlı kalırsa (çoğunlukla HDMI'da) **Geri dön** düğmesi çıkar.
- **Başka girişteyken kapalı say** (monitör başına, Ayarlar'da girişlerinin altında, başta kapalı): o monitörü menü çubuğundan başka bir girişe geçirince Mac birkaç saniye sonra onu çıkarılmış sayar; imleç oraya kaçmaz, pencereleri diğer ekranlara geçer. Panel onu **Kapalı sayılıyor** ve **Geri getir** ile gösterir; buna ya da Mac'in kendi girişine basmak ekranı yeniden açar ve monitörü Mac'e geçirir.
- Bunu hemen yapması için Missing'in hâlâ görebildiğin bir ekran olduğunu bilmesi gerekir: Mac'in kendi ekranı açık, başka bir monitör bu Mac'i gösteriyor ya da o ekranı daha önce onayladın. Yoksa diğer ekranlarında 15 saniyelik bir soru çıkar, **Monitör A kapalı sayılıyor**: **Kalsın** kapalı tutar ve o ekran bir daha sorulmaz; **Geri al** ya da yanıt vermemek onu geri getirir. Açık kalacak başka ekran yoksa hiçbir şey kapatılmaz ve panel birkaç saniye **Kapalı sayılmadı** gösterir. Missing ekranları çıkarken, bir sonraki açılışta, öbür ekran gidince ve düğmeyi ya da özelliği kapatınca geri verir.
- Monitörü kendi düğmeleriyle bu Mac'e döndürürsen kapalı sayılan ekran, monitör Mac'e yanıt verdiği sürece birkaç saniyede kendiliğinden geri gelir. Geri gelmeyen ekran yeniden denenir; Missing beklenmedik biçimde kapanırsa küçük bir bekçi süreç ekranı yeniden açar.

Sınırlar: monitörün DDC/CI desteklemesi gerekir, bazıları komutları yok sayar. Monitör başka girişe geçince Mac çoğu zaman onunla konuşamaz; geri dönmek için monitörün kendi düğmesini ya da öbür cihazı kullan. Aynı nedenle **Geri getir**'den sonra da monitörün kendi giriş düğmesi gerekebilir; monitörün düğmeleriyle yapılan geçiş ancak monitör Mac'e yanıt veriyorsa fark edilir. Aynı modelden iki monitör birbirinden ayırt edilemediği için kapalı sayılmaz; girişleri yine değiştirilebilir. Sadece Apple Silicon; DisplayLink yuvalarından çalışmaz.

## Dosyalar

<div align="center"><img src="docs/images/tr/files.gif" alt="Animasyon: Dosyalar'da ⌘ ve Tab'ın üstündeki tuşla sekme değiştirme, önizlemede fotoğraf işaretleme ve video düzenleyicide S ile parçayı bölme" width="640"></div>

Missing'in Finder'dan ayrı, kendi dosya penceresi. **Ayarlar › Dosyalar**'dan, menü çubuğu panelindeki Dosyalar kutucuğundan ya da Dock'a eklediğinde Missing'in Dock simgesinden açılır.

- **Dört tema:** Missing, Finder, Windows ve Cam. Hepsi sistemin açık ya da koyu görünümüne uyar.
- **Görünümler:** liste (**⌘1**), gerçek küçük resimli simgeler (**⌘2**) ve sütunlar (**⌘3**). **⇧⌘P** sağda bir önizleme bölmesi açar.
- **Sekmeler:** **⌘T** yeni sekme açar; orta tuş ya da **⌘W** kapatır. Yol çubuğundaki bir klasöre orta tuşla ya da **⌘** ile tıklamak onu yandaki yeni sekmede açar. **⌘"** (ABD klavyesinde **⌘`**) sekmeleri ⌘Tab gibi kartlarla gösterir. Sekmeyi çubukta sürükleyerek sırasını değiştir, çubuğun dışına çekerek kendi penceresine ayır ya da başka bir Dosyalar penceresinin sekme çubuğuna bırakarak oraya taşı; **+** üzerine bırakılan klasör yeni sekmede açılır.
- **Adres çubuğu:** yola tıkla ya da **⌘L**'ye bas, bir klasör yaz. **⇧⌘G** bir klasöre gider.
- **Arama (⌘Space):** dosya aramayı bulunduğun klasörde açar; **Tab** aramayı bütün Mac'e genişletir.
- **Önizleme (Space):** temaya uyan bir önizleme penceresi; odağı almaz, oklar seçimi değiştirmeye devam eder. İki parmakla kıstırmak ya da **⌥** + fare tekerleği fotoğrafı ve videoyu işaretçiye doğru yakınlaştırır; çift tık geri döndürür.
- **Fotoğraf işaretleme:** kalem, fosforlu kalem, ok, dikdörtgen, elips ve yazı, geri almayla. Asıl dosyanın üstüne kaydet (eskisi Çöp Sepeti'ne gider) ya da yanına yeni dosya olarak.
- **Ses ve video düzenleyici:** zaman çizelgesinde kes, kırp, böl, yer değiştir, birleştir. Asıl dosyanın üstüne, yeni dosya olarak kaydet ya da MP4 (H.264 veya HEVC), MOV, M4A, WAV, AIFF veya CAF olarak dışa aktar. Aynı biçimde kalan kesimler yeniden kodlanmadan yazılır. Düzenleyici, Missing'in içindeki küçük bir uygulama olan **Missing Video**'da çalışır: Dock'ta kendi simgesi, ⌘Tab'da kendi yeri var; son penceresi kapanınca kapanır. Kaydedilmemiş değişiklikler varken çıkarken ya da oturumu kapatırken önce her düzenlenen video için sorar.
- **Toplu yeniden adlandırma:** iki ya da daha çok öğe seçip Yeniden adlandır'ı seç. Pencerede gördüğün sırayla `ad-1`, `ad-2`, … olurlar, her biri kendi uzantısını korur; onaylamadan önce önizlemesini görürsün. Tek bir **⌘Z** hepsini geri alır.
- **Kenar çubuğu:** Finder'la eşitlenen sık kullanılanlar, boş alanı yazan ve çıkarma düğmeli diskler, bulut klasörleri, etiketler, Son Kullanılanlar, Çöp Sepeti ve Ağ.
- **Durum çubuğu:** öğe sayısı, diskteki boş alan (harici disklerde de doğru) ve bir `|` işaretinden sonra bulunduğun klasörün boyutu.
- **Kopyalama:** bir kart ne kadarının bittiğini ve kalan süreyi gösterir; **×** iptal eder ve yarım kalan dosyayı siler.
- **Sağ tık menüsü:** dosya türüne göre hızlı işlemler (resmi döndür, dönüştür, boyutlandır, PDF yap ya da birleştir, videoyu dönüştür ya da küçült, sesi çıkar ya da dönüştür), Bilgi al, Sıkıştır, Paylaş ve daha fazlası.

<div align="center"><img src="docs/images/tr/rename.png" alt="7 öğeyi yeniden adlandır: ad lizbon, bir tire ve ilk numara 1; IMG_2041.jpg'den lizbon-1.jpg'ye, clip-03.mov'dan lizbon-5.mov'a uzanan önizleme" width="456"></div>

İkisi de başta kapalı iki seçenek: **Dock'taki Finder**, Dock'ta Finder'a tıklayınca Dosyalar'ı açar (gerçek Finder için ⌥ basılı tut). **Finder yerine Dosyalar**, diğer uygulamalardaki "Finder'da göster"i ve masaüstündeki klasörleri Dosyalar'da açar.

## B-roll videolar

<div align="center"><img src="docs/images/tr/broll.gif" alt="Animasyon: B-roll video oluştur penceresi geçiş kartları oynarken, ardından iki hareketli yazıyla, Film yanığının sıcak ışık süpürmesiyle, Kesintisiz, Hızlı kaydırma ve Glitch ile geçen hazır video, sonra efekt kitaplığı açık düzenleyicideki sonuç" width="600"></div>

Dosyalar'da iki ya da daha çok görsel ve video seç, sağ tıkla, **B-roll video oluştur…**'u seç. Missing onları geçişli kısa bir videoya kurgular; Mac'inde, internetsiz.

- **Geçişler:** her yerde Çözülme, Film yanığı, Kesintisiz, Hızlı kaydırma, Yakınlaşma, Işık sızması, Flaş, Glitch, Dönme ya da Kesme; veya **Karışık**. Her kart geçişi ilk iki öğende canlı oynatır.
- **Biçim ve tempo:** yatay, dikey ya da kare; Sakin, Dengeli ya da Hızlı.
- **Kurgu kendiliğinden:** görseller yavaşça yakınlaşır ya da kayar, yan yana iki görsel aynı hareketi yapmaz. Missing her videonun en iyi birkaç saniyesini, en net ve en hareketli kısmını alır; enerjik geçişlere hızlanarak girer ve çıkar.
- **Sonrası senin:** sonuç düzenleyicide klip klip açılır. Bir geçiş işaretine tıklayıp geçişi ya da süresini değiştir; klibin hızını, görselin süresini ve hareketini değiştir; klip ekle ya da çıkar; yeni bir karışım için **Yeniden karıştır**.
- **Katmanlar:** ana izin üstündeki katmanlara görsel, video ve yazı, altındaki katmanlara ses ekle; ekledikçe satırlar açılır ya da **+** ile boş bir görüntü veya ses satırı ekle. Öğeleri taşı, kırp, böl; kenarlara ve oynatma çizgisine yapışırlar. Her katmanın kendi ses düzeyi, sessiz ve gizle düğmesi var; kliplerin kendi sesi ve geçiş sesleri de ayrı ayarlanır. Satırın menüsü onu yukarı ya da aşağı taşır veya siler. Zaman çizelgesini uzatmak için görüntünün altındaki ayracı sürükle; çift tık otomatik yüksekliğe döndürür.
- **Kaydırma ve tam uzunluk:** kaydırma aracıyla (**Y** ya da **⌥** ile sürükle) kısaltılmış klip yerinde ve aynı uzunlukta kalır; videonun hangi kısmını göstereceğini sağa sola kaydırırsın. **Tam uzunluk** klibi tek adımda videonun tamamına getirir.
- **Klip ayarları:** bir klip, katman öğesi ya da yazı seç; sağdaki panelde **Dönüşüm** (büyütme, ayrı genişlik ve yükseklik, konum, döndürme, çevirme), **Kırpma** (her kenar ve yumuşaklık), **Birleştirme** (katmanlar için karışım kipi, opaklık) ve **Sığdırma** (Otomatik, Doldur, Sığdır, Uzat; yuvarlak köşeler) var. Yazılarda Dönüşüm ve Birleştirme bulunur. Değeri yaz ya da kaydırıcıya çift tıklayıp sıfırla; görüntüde sürükleyerek taşı, köşesinden sürükleyerek büyüt.
- **Efektler:** **Efektler** yedi grupta (Hareket, Renk, Işık, Bulanıklık, Stil, Çarpıtma, Retro) 68 efektlik bir kitaplık açar; her kart kendini önizler, adla aranır. **+** ile, çift tıklayarak ya da bir klibin, katman öğesinin veya görüntünün üstüne sürükleyerek ekle. Klip başına en çok altı; her birinin kendi miktarı, düğmesi ve sırası var. Efektli kliplerde **fx** yazar.
- **Yazılar:** üç sekmede 174 hareketli tasarım: **Tipografi** (79), **Alt bant** (62) ve kendi görselini (PNG, JPEG, HEIC, PDF ya da SVG) canlandıran **Logo** (33). Adla ara, hareketini görmek için kartın üstüne gel. Birini seç, sonra yazılarını, yazı tipini, boyutunu, renklerini ve yerini değiştir.
- **Geçiş sesleri:** dört grupta 28 ses (vuşlar, vuruşlar, yükselişler, dokular). Her geçişe ona uyan biri eklenir; tek bir geçiş için başka bir ses ya da sessiz seç, ya da hepsini birden kıs. **Ses › Efekt sesleri** bir sesi ses satırına da koyar.
- **Kaydet** ilk dosyanın yanına yeni bir `B-roll.mp4` yazar. Asıl dosyalara dokunulmaz.

<div align="center"><img src="docs/images/tr/broll-editor.png" alt="B-roll düzenleyici: solda efekt kitaplığı, sahnede seçili döndürülmüş bir resim içinde resim ve sağda Dönüşüm ayarları, yazı ve görsel taşıyan iki katmanın üstünde eklenmiş boş bir satır, fx işaretli klipler, geçiş sesleri satırı ve iki ses katmanı" width="640"></div>

<div align="center"><img src="docs/images/tr/broll-effects.png" alt="Efekt kitaplığının Renk grubu ve yanında bir klibin ayarları: Dönüşüm açık; Kırpma, Birleştirme ve Sığdırma kapalı; düğmeleri ve kaydırıcılarıyla üç efekt, Soğuk, Film greni ve El kamerası" width="460"></div>

<div align="center"><img src="docs/images/tr/broll-titles.png" alt="Tipografi sekmesinde yazı galerisi, Alt bant ve Logo sekmeleri ve bir arama alanı: Büyük başlık, Yığın, Daktilo, Kelime kelime, Zarif, Çerçeve, Neon, Parazit, Çıkartma, Alıntı, Fosforlu ve Yükselen blok" width="640"></div>

Ayarlar › Özellikler'de Dosyalar penceresinin altında kendi düğmesi var.

## Finder ve Dock

<div align="center"><img src="docs/images/tr/finder.gif" alt="Animasyon: Finder öndeyken ⌘Space ekrandaki klasörde arama yapan bir çubuk açar" width="640"></div>

- **Dosya ara:** Finder öndeyken **⌘Space**, yazdıkça dosya adlarını bulan Spotlight benzeri bir çubuk açar; arama baktığın klasörün içindedir. **Tab** aramayı bütün Mac'e genişletir. **Space** Hızlı Bakış'ı açar, **⌘↩** dosyayı Finder'da gösterir, **⌘⌫** Çöp Sepeti'ne taşır. Başka her yerde ⌘Space yine Spotlight'tır. Sadece dosya adları indekslenir, içerikler asla.
- **Finder'da fare tuşları:** farenin yan tuşları klasörlerde geri ve ileri gider.
- **Dock'a sürükle-bırak:** bir dosyayı Dock'taki uygulamanın üstünde tut; uygulama hemen öne gelir, dosyayı penceresine bırakırsın.

## Mouse

**⌥ + tekerlekle yakınlaştır.** **⌥** basılıyken tekerleği çevir: Google Chrome'da ve Dosyalar penceresinde, trackpad'de iki parmakla kıstırır gibi yakınlaştırır. Başka her yerde, trackpad'de ve Magic Mouse'ta ⌥ + kaydırma eskisi gibi davranır. Kendi düğmesi var, Mouse özelliği kapalıyken de çalışır.

**Ayarlar › Mouse**, fareler için (trackpad ve Magic Mouse'a dokunulmaz):

- **Kaydırma:** adım, hız kazancı ve süreyle yumuşak kaydırma; ya da hızlanmalı, satır satır veya piksel piksel. Basılı tutunca kaydırmayı hızlandıran, yana çeviren ya da yumuşatmayı kapatan tuşlar.
- **İmleç:** hızlanmayı kapat ya da hızlanmayı ve hızı ayrı ayarla. Missing kapanınca imleç sistem ayarına döner.
- **Tuşlar:** her uygulamada geri ve ileri, orta tuşla otomatik kaydırma, hareketle komut, herhangi bir tuşa ya da kısayola bir eylem atama.
- **Cihaza, ekrana ve uygulamaya göre:** her ayar bütün farelere, tek bir fareye, tek bir ekrana ya da tek bir uygulamaya uygulanabilir.
- LinearMouse ya da Mos ayarlarını **içe aktar**.

## Sistem

### Uyanık tut

<div align="center"><img src="docs/images/tr/awake.gif" alt="Animasyon: ⌘⇧< uyanık tutmayı açar, çentiğin altında küçük bir fincan ve kalan süre belirir" width="640"></div>

Ekran kapanmasın, Mac uyumasın: süresiz, 15 dakikadan 5 saate kadar ya da seçtiğin bir program açık kaldığı sürece. Menü çubuğu panelinden ya da **⌘⇧<** ile başlat.

- İndirme ya da uzun bir iş için ekran kapansın, sadece Mac uyanık kalsın.
- Sadece şarjdayken, pil azalınca kapat, Missing açılınca başlat.
- Varsayılan olarak kapağı kapatınca Mac yine uyur ve uyanık tutma sonradan kendiliğinden devam etmez. İsteğe bağlı bir ayar, Mac'in kapak kapalıyken de çalışmasını sağlar (bir kez yönetici şifresi ister); yine de şarjdan çekince, harici ekranı çıkarınca, süre sınırı dolunca ya da pil azalınca uyur.

### Pil ve şarj profilleri

Sadece M4 Pro'lu 14 inç MacBook Pro'da; diğer Mac'lerde hiç görünmez. Fişten çekince ekran 600 nit ayarına, 60 Hz'e ve Düşük Güç Modu'na geçer. Şarja takınca 1600 nit (XDR), ProMotion ve Yüksek Güç Modu'na döner. Kendiliğinden geçer, istersen menü çubuğundan elle de geçersin.

### Temizlik

<div align="center"><img src="docs/images/tr/memory.gif" alt="Animasyon: Temizlik › Bellek, uydurma uygulamaları bellek kullanımına göre listeler; biri büyüyüp en üste çıkar, çık denince kapanmaz ve onayla zorla kapatılır" width="590"></div>

**Ayarlar › Temizlik** yedi bölümden oluşur:

- **Durum:** sağlık puanı, işlemci, bellek, diskler, ağ, pil, sıcaklık ve en yoğun süreçler.
- **Bellek:** şu an en çok bellek kullanan on uygulama, yardımcı süreçleri kendi uygulamasına sayılarak, iki saniyede bir yenilenir. **Çık** uygulamadan kapanmasını ister; kapanmazsa **Zorla kapat…** çıkar ve ikinci bir tıklama ister. Missing, Finder ve arka plan uygulamaları buradan kapatılamaz.
- **Temizle:** önbellekler, kayıtlar ve artıklar gruplar halinde, boyutlarıyla; kalmasını istediğinin işaretini kaldır.
- **Kaldır:** bir uygulama seç, kaldırmadan önce onunla birlikte gidecek her dosyayı gör.
- **Disk:** yer kaplayanlar, en büyükten başlayarak, klasör klasör; harici disklerde de.
- **Projeler:** `node_modules`, `target`, `DerivedData` gibi derleme artıkları. Son 7 günde değişen projeler listelenmez.
- **İyileştir:** sistem önbelleklerini ve veritabanlarını yeniden kurar, bozuk tercih dosyalarını onarır. Atlanmasını istediğin işi **Koru** ile işaretle.

Kaldırdığın her şey **Çöp Sepeti**'ne gider; Missing Çöp Sepeti'ni hiç boşaltmaz. Missing hiçbir zaman yönetici parolası istemez: parola gerektiren öğeler gösterilir ve atlanır. Homebrew ile kurulan uygulamalar burada kaldırılmaz (`brew uninstall` kullan). İlk kez bir uygulama kaldırırken macOS, Missing'in **System Events**'i ve macOS 13 ile 14'te **Finder**'ı denetlemesine izin isteyebilir. Temizlik, açık kaynaklı Mole'u ayrı bir program olarak çalıştırır; bkz. [Üçüncü taraf yazılımlar](#üçüncü-taraf-yazılımlar).

## Menü çubuğu paneli

<table>
<tr>
<td width="40%" align="center"><img src="docs/images/tr/panel.gif" alt="Animasyon: menü çubuğu paneli önce ses cihazlarının altında ses düzeyi satırıyla varsayılan düzende, sonra hızlı kutucuklar en üstte, monitör denetimi ardından ve sadece iki ses cihazıyla özelleştirilmiş" width="300"></td>
<td width="60%" align="center"><img src="docs/images/tr/menubar.png" alt="Ayarlar › Menü Çubuğu: taşıma düğmeleri ve anahtarlarıyla bölümler (Ses çıkışı, Ses düzeyi, Ekolayzır, Hızlı, Uyanık tut, Harici monitörler, Alt bağlantılar), gösterilen ses cihazları seçimi ve panelin canlı önizlemesi" width="480"></td>
</tr>
</table>

Menü çubuğundaki yaprağa tıkla: ses çıkışı, ses düzeyi, ekolayzır, hızlı kutucuklar, uyanık tutma ve harici monitörlerin olduğu cam bir panel açılır. İçinde ne olacağını **Ayarlar › Menü Çubuğu** belirler:

- **Bölümler:** her birini aç ya da kapat, sırasını değiştir.
- **Hızlı kutucuklar:** ekranı böl, ekran alıntısı, ekranı kaydet, kaydırmalı, tüm ekran, pencere görüntüsü, Dosyalar, dosya ara, Temizlik, uyanık tut, ekolayzır, sonraki ses cihazı, güç profili, kısayollar, Mouse ve Ayarlar arasından seç, istediğin sırayla diz. Kutucuklarda sadece adları yazar.
- **Ses çıkışı:** bağlı bütün cihazları ya da sadece seçtiklerini göster. Şu an çalan cihaz her zaman görünür.

Ayarların yanındaki önizleme, değiştirdikçe paneli gösterir.

## Kullanmadığını kapat

<div align="center"><img src="docs/images/tr/features.gif" alt="Animasyon: Ayarlar › Özellikler. Dosyalar penceresi, Mouse, Uyanık tut ve Temizlik kapatılınca sayfaları kenar çubuğundan kalkar; ardından arama kutusuna ses yazınca eşleşen ayarlar listelenir" width="820"></div>

**Ayarlar › Özellikler** her özelliği kendi düğmesiyle, kenar çubuğundaki gibi gruplu listeler: Pencereler, Ses, Ekran, Dosyalar, Finder ve Dock, Mouse ve Sistem. Kapattığın özellik kenar çubuğundan, menü çubuğu panelinden, Kısayollar ve İzinler sayfalarından kalkar; izin istemez, çalışmaz. Yeniden açınca ayarları bıraktığın gibidir. Her özelliğin yanındaki **ⓘ** düğmesi ne yaptığını, kısayolunu ve neye ihtiyaç duyduğunu anlatır. Başka bir özelliğe bağlı olan onunla birlikte kapanır ve geri gelir: sekme değiştirici, Finder yerine Dosyalar, Dock'taki Finder ve B-roll video Dosyalar penceresiyle; gruplu görünüm, pencereleri her zaman bul ve tarayıcı profilleri pencere değiştiricilerle; ses tuşlarıyla monitör sesi harici monitörlerle.

Kenar çubuğunun üstündeki **arama kutusu** özellikleri ve ayarları adından bulur.

## Kısayollar

| Kısayol | Ne yapar |
|---|---|
| ⌘Tab · ⌥Tab | Pencere değiştir · önizlemeli |
| ⌘⇧ (⇧'ye dokun) | Sıradaki ses çıkışı |
| ⌘< | Ekranı böl |
| ⌘⇧< | Uyanık tut aç / kapat |
| ⌘⇧3 · ⌘⇧4 · ⌘⇧5 · ⌘⇧6 | Monitör · alan · kayıt · kaydırmalı görüntü |
| ⌘Space (Finder öndeyken) | Dosya ara |
| ⌘Space (Dosyalar'da) | Bulunduğun klasörde ara |
| ⌘" (ABD klavyesinde ⌘`, Dosyalar'da) | Sekme değiştir |
| Space (Dosyalar'da) | Önizle |
| S · I / O · ⌫ · ⌘S (düzenleyicide) | Böl · aralık başı / sonu · sil · kaydet |
| ⌥ + tekerlek (Chrome, Dosyalar) | Yakınlaştır |
| Ses tuşları (ses monitörden çıkarken) | Monitörün sesi · ⌥⇧ ile küçük adımlar |

<div align="center"><img src="docs/images/tr/shortcuts.png" alt="Ayarlar › Kısayollar: canlandırmalı örneğiyle pencere değiştirici grubu ve her tuş için bir satır" width="820"></div>

**Ayarlar › Kısayollar**, açık özelliklerinin bütün kısayollarını özelliğe göre gruplu listeler; başlıcaları kısa bir canlandırmayla gösterilir. Bir satıra sağ tıkla: **Kısayolu değiştir…**, **Kısayolu kapat** ya da **Varsayılan kısayola dön**. Ekran görüntüsü tuşları, ekranı bölme, dosya arama, uyanık tutma ve Dosyalar'ın sekme değiştiricisi ⌘ ya da ⌃ içeren her birleşimi alır; ⌘Tab ve ⌥Tab yalnız kapatılabilir; ses çıkışı kısayolu ⌘⇧ ya da ⌘⇪ olur. macOS'un ya da başka bir Missing kısayolunun kullandığı tuşlar kabul edilmez. Missing'in kısayolu taşınınca ya da kapanınca macOS'un kendisininki (⌘⇧3, ⌘<, Spotlight'ın ⌘Space'i) yine çalışır.

## Ayarları başka bir Mac'e taşı

**Ayarlar › Ayarları Taşı › Dışa aktar…** bütün ayarları tek bir dosyaya, `Missing Ayarları.missingsettings`'e yazar. Öbür Mac'te **İçe aktar…** dosyayı denetler, bir kez sorar, uygular ve Missing'i yeniden açar; **Geri al** 24 saat boyunca öncekilere döndürür. Ev klasörünün yolu dosyaya yazılmaz (yollar `~/…` olarak saklanır); cihaz, disk ve klasör adları yazılır. Açık sekmeler, geçmiş, kapalı sayılan ekranlar, girişte başlatma ve verilen izinler her Mac'te kendinde kalır; yeni Mac'te monitörlerin **Bu Mac** girişini yeniden seçersin. Kurulumun ilk sayfası da böyle bir dosyayı alabilir.

## Gizlilik ve izinler

<div align="center"><img src="docs/images/tr/setup.png" alt="İlk kurulum: Missing'e hoş geldin, Pencereler ve Ses özellikleri anahtarlarıyla tek tek listelenmiş, ⌘Tab değiştirici, Ekranı böl, Ses cihazı kısayolu ve Ekolayzır seçili, Erişilebilirlik isteyenlerde sarı işaret, her birinin yanında bilgi düğmesi, Ayar dosyasından al… ve Devam" width="420"></div>

İlk açılışta her özellik tek tek listelenir ve sen seçene kadar kapalıdır; Erişilebilirlik isteyenlerde sarı bir işaret var, **ⓘ** düğmesi her birinin tam olarak neye ihtiyaç duyduğunu söyler. Missing sonra yalnız seçtiklerinin istediğini sorar; kapalı özellik hiçbir şey istemez: Erişilebilirlik isteyen bir özellik açık değilse Missing bu izni hiç sormaz ve tuş dinleyicisi kurmaz. Güncelleme özelliklerini olduğu gibi bırakır, yeni bir şey sormaz. **Ayarlar › Genel › Kurulum** seçimi yeniden yaptırır. **Ayarlar › İzinler** özelliklerinin kullandığı izinleri gösterir:

- **Erişilebilirlik:** kısayollar, ses tuşları, ⌥ + tekerlekle yakınlaştırma ve pencerelere geçmek, kapatmak, yerleştirmek için.
- **Ekran Kaydı:** pencere önizlemeleri, ekran görüntüsü ve ekran kaydı için.
- **Tam Disk Erişimi:** isteğe bağlı, bütün diskte arama için.
- Ekolayzır ve ses dengeleyici bir kez ses kaydı izni ister; hiçbir şey kaydedilmez.

Mac'inden hiçbir şey çıkmaz. Tek ağ istekleri GitHub Releases'teki güncelleme denetimi ve indirmesidir; otomatik denetim kapatılabilir. Dosya arama sadece bu Mac'te dosya adlarının indeksini tutar, dosya içeriklerini asla okumaz. Missing donarsa, çökerse ya da işlemciyi uzun süre meşgul ederse o sırada ne yaptığını `~/Library/Logs/Missing` klasörüne yazar (**Ayarlar › Hakkında › Kayıtları göster**); bu dosyalar bu Mac'te kalır, içlerinde dosya ya da klasör adı yoktur.

## Kurulum ve güncelleme

```bash
curl -fsSL https://raw.githubusercontent.com/firewallstudio/Missing/main/install.sh | bash
```

Betik son sürümü indirir, sadece Missing sertifikasıyla imzalıysa kurar ve **Uygulamalar** klasörüne koyar. Ya da [Releases](https://github.com/firewallstudio/Missing/releases/latest) sayfasından `Missing.zip`'i (yaklaşık 30 MB) indirip `Missing.app`'i **Uygulamalar** klasörüne sürükle.

Missing kendini uygulamanın içinden günceller, her zaman `/Applications`'a kurar ve sadece kendi sertifikasıyla imzalı sürümleri kurar. Aynı anda tek bir Missing çalışır.

Missing, Apple'ın ücretli geliştirici programında değil. Zip'i tarayıcıdan indirdiysen ve macOS engellerse **Sistem Ayarları › Gizlilik ve Güvenlik**'te **Yine de Aç**'a bas ya da `xattr -dr com.apple.quarantine /Applications/Missing.app` çalıştır.

Tüm sürümler aynı sertifikayla imzalanır (`signing/Missing.pem`, "Missing Code Signing"); macOS izinlerini güncellemelerde korur. 4.3.22'ye kadarki sürümler `signing/AudioTab.pem` ile imzalıydı; onlardan 4.3.23 ve sonrasına geçmek için bir kere elle indirmek gerekir ve macOS Missing'in izinlerini bir kez yeniden ister.

## Kaynaktan derleme

```bash
./build.sh             # bu Mac için Missing.app
./build.sh --install   # derle ve /Applications'a kur
./release.sh           # VERSION'daki sürümü imzalayıp yayınlar (Missing Code Signing anahtarı gerekir)
```

`build.sh`, Command Line Tools'taki `swiftc` ile derler; Xcode projesi gerekmez. Missing macOS 13 ve sonrasında çalışır.

## Üçüncü taraf yazılımlar

Missing, GNU General Public License v3.0 lisanslı açık kaynak Mac temizleyicisi [Mole](https://github.com/tw93/Mole)'nin `V1.75.0` sürümünü (commit `9c8d45c`) içerir. Mole değiştirilmeden eklenmiştir ve ayrı bir program olarak çalışır; Missing'in MIT lisansı onu kapsamaz. Dosyaları, lisansı ve notları bu depoda [`Vendor/mole/`](Vendor/mole/) klasöründe (`LICENSE`, `VERSION`, `README.md`, `THIRD-PARTY.md`), uygulamada `Missing.app/Contents/Resources/mole/` içindedir. Go programları `analyze` ve `status` dahil tam kaynak kodu: <https://github.com/tw93/Mole/tree/V1.75.0>. Missing'in Mole projesiyle bir bağı yoktur ve Mole tarafından onaylanmamıştır.

Mouse özelliği LinearMouse'tan (MIT) uyarlanan teknikler kullanır; bkz. [`docs/THIRD-PARTY-NOTICES.md`](docs/THIRD-PARTY-NOTICES.md).

28 geçiş sesi Missing için, ses efektlerini kodla sentezleyen açık kaynak bir araç olan [earshot](https://github.com/Leonxlnx/earshot) (MIT) ile üretildi; ondan hiçbir ses dosyası kopyalanmadı ve earshot uygulamada yer almaz.

## Lisans

Missing [MIT lisansı](LICENSE) ile yayınlanır.

---

Mac'inde hâlâ eksik bir şey mi var? [Öner](https://github.com/firewallstudio/Missing/issues/new?template=feature_request.yml) ya da sen de istediğin [önerilere](https://github.com/firewallstudio/Missing/issues?q=label%3Aidea) 👍 ver.

Aynı yapımcıdan: [Missing Sound](https://github.com/firewallstudio/missing-sound) bir sesi klonlar ve uzun metinleri kendi bilgisayarında sesli okur.

<sub>Görseller Missing'in kendi arayüzünden, uydurma adlar ve verilerle çizildi.</sub>
