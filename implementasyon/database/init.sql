-- Makale Table I: Parameters from S1-C and S1-U interfaces
CREATE DATABASE IF NOT EXISTS lte_monitoring;
USE lte_monitoring;

CREATE TABLE IF NOT EXISTS lte_metrics (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    timestamp DATETIME NOT NULL,
    
    -- eNodeB parameters (Makale Table I)
    eNB_eNBId INT COMMENT 'eNodeB Identification',
    eNBcellConfig0phyCellId SMALLINT COMMENT 'Physical Cell ID (0-503)',
    eNBcellConfig0phichResource VARCHAR(20) COMMENT 'Physical Resource Allocation',
    eNBcellConfig0ulBandwidth TINYINT COMMENT 'UL Bandwidth (MHz)',
    eNBcellConfig0dlBandwidth TINYINT COMMENT 'DL Bandwidth (MHz)',
    eNBcellConfig0dlPdschPower FLOAT COMMENT 'PDSCH Power Channel (dBm)',
    eNBcellConfig0ulPuschPower FLOAT COMMENT 'PUSCH Power Channel (dBm)',
    
    -- UE parameters
    UE_ueConfig0imsi VARCHAR(15) COMMENT 'UE IMSI',
    
    -- Traffic parameters (Makale Table I - No. 8, 9)
    mac_stats_total_bytes_sdus_ul BIGINT DEFAULT 0 COMMENT 'Data volume uplink',
    mac_stats_total_bytes_sdus_dl BIGINT DEFAULT 0 COMMENT 'Data volume downlink',
    
    -- QoS parameters (Makale Table I - No. 10)
    LC_lcUeConfig0lcConfig2qci TINYINT COMMENT 'QoS Class Identifier (1-9)',
    
    -- Additional parameters (Makale Table II - selected for ML)
    eNBcellConfig0siConfigsfn INT,
    eNBcellConfig0ulFreq INT COMMENT 'UL Frequency (MHz)',
    eNBcellConfig0dlFreq INT COMMENT 'DL Frequency (MHz)',
    LClcUeConfig0rnti INT,
    
    -- ML target variable
    network_degraded TINYINT DEFAULT 0 COMMENT '0=Normal, 1=Degraded',
    
    INDEX idx_timestamp (timestamp),
    INDEX idx_imsi (UE_ueConfig0imsi),
    INDEX idx_enb (eNB_eNBId),
    INDEX idx_degraded (network_degraded)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Makale: "BDR (Batch of Data Records) exported every 5 minutes"
CREATE TABLE IF NOT EXISTS bdr_exports (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    export_time DATETIME NOT NULL,
    record_count INT NOT NULL,
    status ENUM('success', 'failed') DEFAULT 'success',
    INDEX idx_export_time (export_time)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Insert sample data for testing
INSERT INTO lte_metrics 
(timestamp, eNB_eNBId, eNBcellConfig0phyCellId, eNBcellConfig0phichResource,
 eNBcellConfig0ulBandwidth, eNBcellConfig0dlBandwidth, 
 eNBcellConfig0dlPdschPower, eNBcellConfig0ulPuschPower,
 UE_ueConfig0imsi, mac_stats_total_bytes_sdus_ul, mac_stats_total_bytes_sdus_dl,
 LC_lcUeConfig0lcConfig2qci, eNBcellConfig0siConfigsfn,
 eNBcellConfig0ulFreq, eNBcellConfig0dlFreq, LClcUeConfig0rnti,
 network_degraded)
VALUES 
(NOW(), 1, 50, 'ONE', 20, 20, -25.0, -30.5, '001010000000001', 1024000, 5120000, 5, 100, 1800, 2100, 1234, 0),
(NOW(), 1, 50, 'HALF', 20, 20, -23.5, -28.0, '001010000000002', 2048000, 10240000, 7, 200, 1800, 2100, 1235, 0),
(NOW(), 1, 50, 'ONESIXTH', 20, 20, -40.0, -45.0, '001010000000003', 512000, 1024000, 9, 300, 1800, 2100, 1236, 1);

SELECT 'Database setup completed!' as Status;
SELECT COUNT(*) as 'Total Records' FROM lte_metrics;