# 🏥 Hospital Appointment System — Terraform Infrastructure

A production-ready AWS infrastructure for a hospital appointment booking web application. Built with Terraform, it provisions a Node.js backend on EC2 connected to a private MySQL RDS database inside a custom VPC.

---

## 📐 Architecture Overview

```
Internet
    │
    ▼
Internet Gateway
    │
    ▼
Public Subnet (10.0.1.0/24) — us-east-1a
    │
    ▼
EC2 Instance (t3.micro)          ←──── Security Group: SSH/HTTP/3000
    │  Node.js App on port 3000
    │
    ▼
Private Subnets
  ├── 10.0.4.0/24 (us-east-1a)
  └── 10.0.5.0/24 (us-east-1b)
         │
         ▼
    RDS MySQL (db.t3.micro)      ←──── Security Group: port 3306 from EC2 only
```

---

## 🗂️ Resources Provisioned

| Resource | Name | Details |
|---|---|---|
| VPC | `hospital-vpc` | CIDR `10.0.0.0/16`, DNS enabled |
| Public Subnet | `hospital-public-subnet` | `10.0.1.0/24`, us-east-1a |
| Private Subnet 1 | `hospital-private-subnet-1` | `10.0.4.0/24`, us-east-1a |
| Private Subnet 2 | `hospital-private-subnet-2` | `10.0.5.0/24`, us-east-1b |
| Internet Gateway | `hospital-igw` | Attached to VPC |
| Route Table | `hospital-public-rt` | Routes `0.0.0.0/0` → IGW |
| EC2 Instance | `hospital-web-server` | Amazon Linux 2023, t3.micro |
| RDS MySQL | `hospital-db` | MySQL, db.t3.micro, 20 GB gp3 |
| EC2 Security Group | `hospital-ec2-sg` | SSH (22), HTTP (80), App (3000) |
| RDS Security Group | `hospital-rds-sg` | MySQL (3306) from EC2 SG only |
| DB Subnet Group | `hospital-db-subnet-group` | Spans both private subnets |

---

## ⚙️ Application Stack

- **Runtime:** Node.js (installed via `dnf`)
- **Framework:** Express.js
- **Database Driver:** `mysql2`
- **Process Manager:** systemd (`hospital-app.service`)
- **Port:** `3000`

The app exposes a hospital appointment booking form. Submitted data (name, phone, date, time, department) is stored in the `appointments` table in RDS MySQL (`hospitaldb`).

---

## 📋 Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/downloads) >= 1.5.0
- AWS CLI configured with appropriate credentials (`aws configure`)
- An existing EC2 Key Pair in `us-east-1`

---

## 🚀 Quick Start

### 1. Clone the repository

```bash
git clone <your-repo-url>
cd <repo-directory>
```

### 2. Initialize Terraform

```bash
terraform init
```

### 3. Configure variables

Create a `terraform.tfvars` file:

```hcl
key_name    = "your-existing-key-pair-name"
db_username = "admin"
db_password = "YourSecurePassword123!"
```

> **Security tip:** Never commit `terraform.tfvars` with real credentials. Add it to `.gitignore`.

### 4. Preview the plan

```bash
terraform plan
```

### 5. Apply

```bash
terraform apply
```

Type `yes` when prompted. Provisioning takes approximately **5–10 minutes** (RDS takes the longest).

---

## 📤 Outputs

After a successful apply, Terraform prints:

| Output | Description |
|---|---|
| `website_url` | Full URL to access the app, e.g. `http://<public-ip>:3000` |
| `ec2_public_ip` | Public IP of the EC2 instance |
| `rds_endpoint` | Internal DNS endpoint of the RDS instance |

Open the `website_url` in your browser to access the appointment form.

> **Note:** The Node.js app waits for the RDS instance to become available on startup (retries every 10 seconds, up to 30 attempts). Allow ~2–3 minutes after EC2 is running before the app is fully ready.

---

## 🔧 Variables Reference

| Variable | Description | Default |
|---|---|---|
| `key_name` | Name of an existing EC2 Key Pair | `abc` |
| `db_username` | RDS master username | `admin` |
| `db_password` | RDS master password (sensitive) | `SecurePass123!` |

---

## 🔒 Security Notes

- SSH (port 22) is open to `0.0.0.0/0`. For production, restrict this to your IP: `cidr_blocks = ["YOUR_IP/32"]`.
- The RDS instance is **not** publicly accessible. It only accepts connections from the EC2 security group on port 3306.
- The `db_password` variable is marked `sensitive` in Terraform and won't appear in plan output, but it **is** embedded in the EC2 user data script. For production use, consider [AWS Secrets Manager](https://aws.amazon.com/secrets-manager/).
- `deletion_protection` is disabled and `skip_final_snapshot = true` — suitable for dev/test only. Enable both for production.

---

## 🗃️ Database Schema

The app auto-creates the following table on first startup:

```sql
CREATE TABLE IF NOT EXISTS appointments (
  id               INT AUTO_INCREMENT PRIMARY KEY,
  name             VARCHAR(255) NOT NULL,
  phone            VARCHAR(20)  NOT NULL,
  appointment_date DATE         NOT NULL,
  appointment_time VARCHAR(50)  NOT NULL,
  department       VARCHAR(100) NOT NULL,
  created_at       TIMESTAMP    DEFAULT CURRENT_TIMESTAMP
);
```

---

## 🔗 SSH Access

```bash
ssh -i /path/to/your-key.pem ec2-user@<ec2_public_ip>
```

### Check app status

```bash
sudo systemctl status hospital-app
sudo journalctl -u hospital-app -f   # live logs
```

---

## 🧹 Destroy

To tear down all resources:

```bash
terraform destroy
```

Type `yes` when prompted. All AWS resources (EC2, RDS, VPC, etc.) will be deleted.

---

## 📁 File Structure

```
.
├── main.tf          # All Terraform resources
└── README.md        # This file
```

---

## 🤝 Contributing

1. Fork the repo
2. Create a feature branch (`git checkout -b feature/my-change`)
3. Commit your changes
4. Open a Pull Request

---

## 📜 License

MIT
<img width="731" height="167" alt="Screenshot 2026-05-30 142910" src="https://github.com/user-attachments/assets/b9a1946a-ed11-47ee-ae27-99abc2331eab" />

<img width="1920" height="902" alt="Screenshot 2026-05-30 142829" src="https://github.com/user-attachments/assets/3174640a-b4fa-4dd4-9e9c-c833ed661883" />

<img width="1915" height="853" alt="Screenshot 2026-05-30 142805" src="https://github.com/user-attachments/assets/9b832f85-88e6-489f-934a-753a4d176faa" />
