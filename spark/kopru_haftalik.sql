-- Oturum 6 | Ödev: bir hafta önceyle karşılaştırma
-- Bu dosyayı siz dolduruyorsunuz. Çalıştırma, terminalde depo kökünden:
--   bash oturumlar/06/spark.sh -f spark/kopru_haftalik.sql
-- Dosya kendi başına çalışır: ikinci kez çalıştığında aynı tabloyu verir.

-- Adım 1. lake.gold.kopru_haftalik tablosu
-- Kaynak: lake.gold.kopru_saatlik. Her köprü, gün ve saat için bir satır. Kolonlar:
--   kopru, tarih, saat, ort_arac  kaynak tablodaki gibi
--   gecen_hafta                   aynı köprüde, 7 gün önce, aynı saatteki ort_arac
--   fark                          ort_arac - gecen_hafta, bir ondalıkla
-- 7 gün önceki satırı olmayan satırlar tabloya girmez.
CREATE OR REPLACE TABLE lake.gold.kopru_haftalik
USING iceberg
AS
SELECT
    b.kopru,
    b.tarih,
    b.saat,
    b.ort_arac,
    g.ort_arac AS gecen_hafta,
    ROUND(b.ort_arac - g.ort_arac, 1) AS fark
FROM lake.gold.kopru_saatlik AS b
JOIN lake.gold.kopru_saatlik AS g
    ON b.kopru = g.kopru
    AND b.saat = g.saat
    AND g.tarih = DATE_SUB(b.tarih, 7);

-- Adım 2. Bakım ekibinin sorusu: gece 03.00'te trafiği haftadan haftaya en çok oynayan köprü
-- Her köprü için saat 3 satırlarında fark'ın mutlak değerinin ortalaması (abs), büyükten küçüğe.
SELECT
    kopru,
    ROUND(AVG(ABS(fark)), 1) AS ort_oynama
FROM lake.gold.kopru_haftalik
WHERE saat = 3
GROUP BY kopru
ORDER BY ort_oynama DESC;

-- Performans notu. Her sorunun altındaki Cevap satırını doldurun; satırlar -- ile başlar.
-- 1. Spark Adım 1'deki join için hangi stratejiyi seçti? Planın hangi satırında gördünüz, neden bu stratejiyi seçti?
-- Cevap:Spark, BroadcastHashJoin yöntemini seçti. Kaynak tablo 208,8 KB olduğu için sağ tarafı (g) bellekte bir hash tablosu olarak dağıtmayı planladı. Böylece eşleşme için iki tarafı da yeniden dağıtması gerekmiyor.
-- 2. lake.gold.kopru_haftalik kaç dosyadan oluşuyor? Bu tabloya partition ekler miydiniz? Neden?
-- Cevap:Haftalık tablo tek dosyadan oluşuyor ve dosya boyutu 261,5 KB. Bu tabloya partition eklemezdim. Zaten küçük olan veriyi daha küçük dosyalara bölmek, sorgularda açılacak dosya sayısını artırabilir.
-- 3. Adım 2'nin sonucuna göre bakım ekibi geçen haftanın gece trafiğine hangi köprüde en az güvenebilir?
-- Cevap:Bakım ekibi geçen haftanın saat 03.00 trafiğine en az Yavuz Sultan Selim Köprüsü'nde güvenebilir. Bu köprüde ortalama mutlak fark 13,1 araçla beş köprü arasındaki en yüksek değerdir.
