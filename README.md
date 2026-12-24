<img src="logo.png" width="112" alt="Yol Gösteren İmleç">

# Yol Gösteren İmleç

Bir programda bir şeyi bulamadığında kısayola basıp soruyorsun. İkinci bir imleç ekranda gidip basacağın yeri gösteriyor. Basınca sıradaki adımı gösteriyor. Senin yerine tıklamıyor.

## Önce

[Claude Code](https://claude.com/claude-code) kurulu olmalı ve giriş yapmış olmalısın. Claude Code ücretsiz Claude planında yok, Pro ya da üstü bir plan gerekiyor. Claude masaüstü uygulamasının Code sekmesini kullandıysan o da olur, ilk seferde açılan pencereden bir kez giriş yapman gerekebilir. Ayrıca API anahtarı gerekmiyor.

## Mac (macOS 14 ve üstü)

Terminal'i aç, bunu yapıştır:

```bash
curl -fsSL https://raw.githubusercontent.com/GrafikBurak/yol-gosteren-imlec/main/kur.sh | bash
```

Açılan pencere neyin eksik olduğunu gösterir. Ekran kaydı iznini ver, yeniden başlat. Sonra **Control + Option + G**.

## Windows (10 ve 11, deneme sürümü)

PowerShell'i aç, bunu yapıştır:

```powershell
irm https://raw.githubusercontent.com/GrafikBurak/yol-gosteren-imlec/main/kur.ps1 | iex
```

Sonra **Ctrl + Alt + G**. Bu sürüm Mac kadar denenmedi, takılırsan bana yaz. Sesle sormak için Windows'un kendi sesle yazması açılır, ilk seferde mikrofon simgesine basman gerekir.

## Kullanırken

- Soruyu tam cümleyle sor: "Son görülmemi nereden kapatabilirim?"
- Yanlış gösterirse kısayola yeniden bas, "orası değil" de.
- Aradığın şey aşağıdaysa "aşağı kaydır" der, kaydırınca yeniden bakar.
- Kapatmak için Esc'e ya da boş bir yere bas.

## Bilmen gereken

- Sorduğun an ekranının görüntüsü Claude'a gider. Şifre ya da özel bir şey açıkken sorma. Görüntü bilgisayarına kaydedilmez.
- Her soru Claude aboneliğinin kullanım hakkından düşer.
- Yanılabilir. Silme, ödeme gibi geri dönüşü olmayan bir şeye basmadan önce kendin de bak.

Fikir [Clicky](https://github.com/farzaa/clicky)'den, kod sıfırdan yazıldı.

[@grafikburak](https://www.instagram.com/grafikburak)
