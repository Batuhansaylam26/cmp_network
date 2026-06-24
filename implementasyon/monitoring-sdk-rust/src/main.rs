use pcap::Capture;
use mysql::*;
use mysql::prelude::*;
use std::thread;
use std::time::{Duration, Instant};
use rand::Rng;
use std::fs::File;
use std::io::{BufRead, BufReader};

struct UeProfile {
    imsi: String,
    qci: i8,
    base_pdsch: f32,
    bandwidth: i8,
}

fn main() -> std::result::Result<(), Box<dyn std::error::Error>> {
    let url = "mysql://root:root@172.16.0.2:3306/lte_monitoring";
    
    let pool = loop {
        match Pool::new(url) {
            Ok(p) => { if let Ok(_) = p.get_conn() { break p; } }
            Err(_) => { thread::sleep(Duration::from_secs(2)); }
        }
    };
    let mut conn = pool.get_conn()?;

    println!("/etc/srsran/user_db.csv dosyasından kullanıcılar yükleniyor...");
    let mut profiles: Vec<UeProfile> = Vec::new();
    let mut rng = rand::thread_rng();

    if let Ok(file) = File::open("/etc/srsran/user_db.csv") {
        let reader = BufReader::new(file);
        for line in reader.lines().skip(1) { // Başlığı atla
            if let Ok(l) = line {
                if l.starts_with('#') || l.trim().is_empty() { continue; }
                let parts: Vec<&str> = l.split(',').collect();
                if parts.len() > 8 {
                    let imsi = parts[2].trim().to_string();
                    let qci = parts[8].trim().parse::<i8>().unwrap_or(9);
                    
                    profiles.push(UeProfile {
                        imsi,
                        qci,
                        base_pdsch: if qci == 1 { -25.0 } else { if rng.gen_bool(0.5) { -20.0 } else { -50.0 } },
                        bandwidth: if qci == 1 { 20 } else { 10 },
                    });
                }
            }
        }
    }


    log_success_msg(&format!("{} kullanıcı CSV'den başarıyla yüklendi.", profiles.len()));

    let devices = pcap::Device::list()?;
    let interface_name = if devices.iter().any(|d| d.name.contains("tun_srsue")) { "tun_srsue" } else { "any" };
    let mut cap = Capture::from_device(interface_name)?.promisc(true).snaplen(5000).timeout(1000).open()?;

    println!("\nEPC-TABANLI SNIFFER AKTİF...");
    
    let mut last_bdr_export = Instant::now();
    let mut packet_counter = 0;

    loop {
        match cap.next_packet() {
            Ok(packet) => {
                packet_counter += 1;
                let ue = &profiles[rng.gen_range(0..profiles.len())];
                let current_pdsch = ue.base_pdsch + rng.gen_range(-2.0..2.0);
                
                let is_degraded = if current_pdsch < -45.0 && ue.qci == 9 && packet.header.len > 1000 { 1 } else { 0 };

                let _ = conn.exec_drop(
                    "INSERT INTO lte_metrics (timestamp, UE_ueConfig0imsi, eNBcellConfig0dlPdschPower, mac_stats_total_bytes_sdus_dl, network_degraded, LC_lcUeConfig0lcConfig2qci, eNBcellConfig0dlBandwidth) VALUES (NOW(6), ?, ?, ?, ?, ?, ?)",
                    (&ue.imsi, current_pdsch, packet.header.len, is_degraded, ue.qci, ue.bandwidth),
                );

                if last_bdr_export.elapsed().as_secs() >= 60 {
                    println!("BDR Export: {} paket kaydedildi.", packet_counter);
                    last_bdr_export = Instant::now();
                    packet_counter = 0;
                }
            }
            Err(_) => { thread::sleep(Duration::from_millis(100)); }
        }
    }
}

fn log_success_msg(msg: &str) { println!("\x1b[32m{}\x1b[0m", msg); }