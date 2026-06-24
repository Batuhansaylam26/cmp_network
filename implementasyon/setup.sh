set -e
set -o pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

DB_CON="lte_db"; EPC_CON="lte_epc"; ENB_CON="lte_enb"; UE_CON="lte_ue"; SNIFFER_CON="rust_sniffer"


log_info "1. Eski konteynerler ve volume'lar temizleniyor..."
docker compose down -v > /dev/null 2>&1 || true

log_info "2. Konteynerler 'bekleme' modunda başlatılıyor..."
docker compose up -d $DB_CON $EPC_CON $ENB_CON $UE_CON

log_info "3. MySQL ($DB_CON) hazır olması bekleniyor..."
until [ "$(docker inspect -f {{.State.Health.Status}} $DB_CON 2>/dev/null)" == "healthy" ]; do
    echo -n "."; sleep 2
done
log_success " MySQL Hazır!"

log_info "4. Veritabanı şeması kuruluyor..."
docker exec -i $DB_CON mysql -uroot -proot lte_monitoring << 'EOSQL'
    CREATE TABLE IF NOT EXISTS lte_metrics (
        id BIGINT AUTO_INCREMENT PRIMARY KEY,
        timestamp DATETIME(6) DEFAULT CURRENT_TIMESTAMP(6),
        UE_ueConfig0imsi VARCHAR(15),
        eNBcellConfig0dlPdschPower FLOAT,
        eNBcellConfig0ulPuschPower FLOAT,
        mac_stats_total_bytes_sdus_dl BIGINT,
        network_degraded TINYINT,
        eNBcellConfig0ulBandwidth INT,
        eNBcellConfig0dlBandwidth INT,
        LC_lcUeConfig0lcConfig2qci INT,
        INDEX idx_timestamp (timestamp)
    ) ENGINE=InnoDB;
EOSQL

log_info "5. Konfigürasyonlar konteynerlere yazılıyor..."
log_info "   user_db.csv örnek dosyadan kopyalanıyor..."
docker exec lte_epc bash -c '
EXAMPLE_FILE=$(find / -name "user_db.csv.example" -type f 2>/dev/null | head -1)
if [ -n "$EXAMPLE_FILE" ]; then
    echo "Örnek dosya bulundu: $EXAMPLE_FILE"
    
    # Örnek dosyayı tamamen kopyala
    cp "$EXAMPLE_FILE" /etc/srsran/user_db.csv
    echo "user_db.csv kopyalandı"
    
    # İçeriği göster
    echo ""
    echo "=== user_db.csv İÇERİĞİ ==="
    cat /etc/srsran/user_db.csv
    echo ""
    
    # Satır sayısı
    LINE_COUNT=$(wc -l < /etc/srsran/user_db.csv)
    echo "Toplam satır: $LINE_COUNT"
    
    # Kullanıcı sayısı (başlık hariç, yorum satırları hariç)
    USER_COUNT=$(tail -n +2 /etc/srsran/user_db.csv | grep -v "^#" | wc -l)
    echo "Kullanıcı sayısı: $USER_COUNT"
else
    echo "Örnek dosya bulunamadı!"
    exit 1
fi
'
docker exec $EPC_CON bash -c "mkdir -p /etc/srsran && cat > /etc/srsran/epc.conf << EOF
[mme]
mme_code = 0x1a
mme_group = 0x0001
tac = 0x0007
mcc = 001
mnc = 01
mme_bind_addr = 172.16.0.3
apn = srsapn

[hss]
db_file = /etc/srsran/user_db.csv

[spgw]
gtpu_bind_addr   = 172.16.0.3
sgi_if_addr      = 172.16.0.1
sgi_if_name      = srs_spgw_sgi
EOF"

docker exec $ENB_CON bash -c "mkdir -p /etc/srsran && cat > /etc/srsran/enb.conf << EOF
[enb]
enb_id = 0x19B
mcc = 001
mnc = 01
mme_addr = 172.16.0.3
gtp_bind_addr = 172.16.0.4
s1c_bind_addr = 172.16.0.4

[rf]
device_name = zmq
device_args = fail_on_disconnect=true,tx_port=tcp://172.16.0.4:2000,rx_port=tcp://172.16.0.5:2001,id=enb,base_srate=23.04e6
EOF"

docker exec $UE_CON bash -c "mkdir -p /etc/srsran && cat > /etc/srsran/ue.conf << EOF
[rf]
device_name = zmq
device_args = fail_on_disconnect=true,tx_port=tcp://172.16.0.5:2001,rx_port=tcp://172.16.0.4:2000,id=ue,base_srate=23.04e6

[usim]
mode = soft
algo = milenage
opc  = 63BFA50EE6523365FF14C1F45F88737D
k    = 00112233445566778899aabbccddeeff
imsi = 001010123456780
EOF"

log_info "6. srsRAN süreçleri başlatılıyor..."

docker exec -d $EPC_CON srsepc /etc/srsran/epc.conf
sleep 5 

if docker exec $ENB_CON ping -c 1 172.16.0.3 > /dev/null; then
    log_success "   Ağ bağlantısı tamam (ENB -> EPC)"
    docker exec -d $ENB_CON srsenb /etc/srsran/enb.conf
else
    log_error "   HATA: ENB, EPC'ye (172.16.0.3) ulaşamıyor!"
fi

sleep 2
docker exec -d $UE_CON srsue /etc/srsran/ue.conf
log_success " Tüm srsRAN bileşenleri fırlatıldı."

log_info "7. Sidecar Sniffer (Rust) başlatılıyor..."
docker compose up -d $SNIFFER_CON

TARGET_COUNT=2000
log_warning "📊 İzleme Başladı. Hedef: $TARGET_COUNT veri."

while true; do
    CURRENT_COUNT=$(docker exec -i $DB_CON mysql -uroot -proot lte_monitoring -sN -e "SELECT COUNT(*) FROM lte_metrics;" 2>/dev/null || echo 0)
    
    if [ "$CURRENT_COUNT" -gt 0 ]; then
        PERCENTAGE=$((CURRENT_COUNT * 100 / TARGET_COUNT))
    else
        PERCENTAGE=0
    fi
    
    echo -ne "${BLUE}[PROGRESS]${NC} Veri: $CURRENT_COUNT / $TARGET_COUNT (%$PERCENTAGE) | $(date +'%H:%M:%S')\r"

    if [ "$CURRENT_COUNT" -ge "$TARGET_COUNT" ]; then
        echo -e "\n"
        log_success "✅ Veri barajı aşıldı!"
        log_info "🧠 ML Modelleri eğitiliyor..."
        docker compose run --rm ml_trainer
        log_success "🚀 Eğitim bitti. Sonuçlar 'outputs/' içinde."
        break
    fi
    sleep 10
done