-- Adım 1: 1 ve 2 Şubat API kayıtlarının tipli görünümü
CREATE OR REPLACE VIEW trafik_api AS
SELECT r.DATE_TIME::TIMESTAMP AS DATE_TIME,
       r.GEOHASH,
       r.LATITUDE::DOUBLE AS LATITUDE,
       r.LONGITUDE::DOUBLE AS LONGITUDE,
       r.MINIMUM_SPEED::BIGINT AS MINIMUM_SPEED,
       r.MAXIMUM_SPEED::BIGINT AS MAXIMUM_SPEED,
       r.AVERAGE_SPEED::BIGINT AS AVERAGE_SPEED,
       r.NUMBER_OF_VEHICLES::BIGINT AS NUMBER_OF_VEHICLES,
       parse_filename(filename) AS _kaynak_dosya,
       strptime(left(parse_filename(filename), 16), '%Y-%m-%dT%H-%M') AS _cekim_zamani
FROM (
    SELECT unnest(result.records) AS r, filename
    FROM read_json(
        [
            'veri/api/trafik_1_subat/*.json',
            'veri/api/trafik_2_subat/*.json'
        ],
        filename = true
    )
);

-- Adım 2: Silver trafik tablosu
CREATE TABLE IF NOT EXISTS lake.silver.trafik (
    DATE_TIME TIMESTAMP,
    GEOHASH VARCHAR,
    LATITUDE DOUBLE,
    LONGITUDE DOUBLE,
    MINIMUM_SPEED BIGINT,
    MAXIMUM_SPEED BIGINT,
    AVERAGE_SPEED BIGINT,
    NUMBER_OF_VEHICLES BIGINT,
    _kaynak_dosya VARCHAR,
    _cekim_zamani TIMESTAMP
)
PARTITIONED BY (month(DATE_TIME));

-- Adım 3: Ocak verisini bronze tablosundan yükle
MERGE INTO lake.silver.trafik AS h
USING (
    SELECT * EXCLUDE (_yukleme_zamani),
           _yukleme_zamani::TIMESTAMP AS _cekim_zamani
    FROM lake.bronze.trafik
    WHERE _kaynak_dosya = 'trafik_2024_01.csv.gz'
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY DATE_TIME, GEOHASH
        ORDER BY _yukleme_zamani DESC
    ) = 1
) AS k
ON h.DATE_TIME = k.DATE_TIME AND h.GEOHASH = k.GEOHASH
WHEN MATCHED AND k._cekim_zamani > h._cekim_zamani THEN UPDATE BY NAME
WHEN NOT MATCHED THEN INSERT BY NAME;

-- Adım 4: Şubat API kayıtlarını yükle
MERGE INTO lake.silver.trafik AS h
USING (
    SELECT *
    FROM trafik_api
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY DATE_TIME, GEOHASH
        ORDER BY _cekim_zamani DESC
    ) = 1
) AS k
ON h.DATE_TIME = k.DATE_TIME AND h.GEOHASH = k.GEOHASH
WHEN MATCHED AND k._cekim_zamani > h._cekim_zamani THEN UPDATE BY NAME
WHEN NOT MATCHED THEN INSERT BY NAME;

-- Adım 5: Dönem toplamlarını ve snapshot sayısını göster
SELECT
    CASE
        WHEN DATE_TIME < TIMESTAMP '2024-02-01' THEN 'Ocak'
        ELSE day(DATE_TIME) || ' Şubat'
    END AS donem,
    COUNT(*) AS satir,
    SUM(NUMBER_OF_VEHICLES) AS arac
FROM lake.silver.trafik
GROUP BY donem
ORDER BY MIN(DATE_TIME);

SELECT COUNT(*) AS snapshot_sayisi
FROM iceberg_snapshots('lake.silver.trafik');