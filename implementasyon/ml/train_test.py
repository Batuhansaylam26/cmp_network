import pandas as pd
import numpy as np
import matplotlib.pyplot as plt
from sqlalchemy import create_engine
from sklearn.model_selection import train_test_split
from sklearn.ensemble import RandomForestClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.preprocessing import StandardScaler
from xgboost import XGBClassifier
from sklearn.metrics import roc_curve, auc
import os

output_dir = 'outputs'
os.makedirs(output_dir, exist_ok=True)

def train_lte_multi_plots():

    engine = create_engine("mysql+pymysql://root:root@172.16.0.2:3306/lte_monitoring")
    
    try:
        df = pd.read_sql("SELECT * FROM lte_metrics", engine)
        
        if df.empty or len(df) < 10:
            print("⚠️ Veritabanı boş veya yetersiz veri var. Eğitim iptal edildi.")
            return

        features = [
            'eNBcellConfig0dlPdschPower', 'eNBcellConfig0ulPuschPower',
            'mac_stats_total_bytes_sdus_dl', 'LC_lcUeConfig0lcConfig2qci',
            'eNBcellConfig0dlBandwidth'
        ]
        
        available_features = [f for f in features if f in df.columns]
        X = df[available_features]
        y = df['network_degraded']


        pos_count = (y == 1).sum()
        neg_count = (y == 0).sum()
        
        if pos_count == 0 or neg_count == 0:
            print("❌ Sınıflandırma için her iki sınıftan da veri olmalı (Normal ve Degraded).")
            return
            
        pos_weight = neg_count / pos_count
        
        X_train, X_test, y_train, y_test = train_test_split(X, y, test_size=0.2, stratify=y, random_state=42)

        scaler = StandardScaler()
        X_train_scaled = scaler.fit_transform(X_train)
        X_test_scaled = scaler.transform(X_test)

        models = {
            "Logistic Regression": LogisticRegression(class_weight='balanced', random_state=42),
            "Random Forest": RandomForestClassifier(n_estimators=100, class_weight='balanced', random_state=42),
            "XGBoost": XGBClassifier(scale_pos_weight=pos_weight, eval_metric='logloss', random_state=42)
        }

        fig, axes = plt.subplots(1, 3, figsize=(20, 6))
        colors = ['#1f77b4', '#ff7f0e', '#2ca02c']

        for (name, model), ax, color in zip(models.items(), axes, colors):
            current_X_train = X_train_scaled if name == "Logistic Regression" else X_train
            current_X_test = X_test_scaled if name == "Logistic Regression" else X_test
            
            model.fit(current_X_train, y_train)
            y_probs = model.predict_proba(current_X_test)[:, 1]
            
            fpr, tpr, _ = roc_curve(y_test, y_probs)
            roc_auc = auc(fpr, tpr)
            
            ax.plot(fpr, tpr, color=color, lw=3, label=f'AUC = {roc_auc:.4f}')
            ax.plot([0, 1], [0, 1], color='gray', linestyle='--')
            
            ax.set_title(f'ROC Curve: {name}', fontsize=14, fontweight='bold')
            ax.set_xlabel('False Positive Rate (FPR)', fontsize=12)
            ax.set_ylabel('True Positive Rate (TPR)', fontsize=12)
            ax.legend(loc="lower right", fontsize=12)
            ax.grid(True, alpha=0.2)
            
            if roc_auc > 0.90:
                ax.text(0.1, 0.8, "Mükemmel Ayrım", bbox=dict(facecolor='white', alpha=0.5))
            elif roc_auc > 0.75:
                ax.text(0.1, 0.8, "İyi Performans", bbox=dict(facecolor='white', alpha=0.5))

        plt.suptitle('LTE Network Degradation - Mikroservis Analizi', fontsize=18, y=1.05)
        plt.tight_layout()
        
        plot_path = f"{output_dir}/lte_individual_roc_plots.png"
        plt.savefig(plot_path, dpi=300, bbox_inches='tight')
        print(f"✅ ROC grafikleri kaydedildi: {plot_path}")

    except Exception as e:
        print(f"❌ Eğitim sırasında hata: {e}")

if __name__ == "__main__":
    train_lte_multi_plots()