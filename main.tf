terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# -------------------
# Variables
# -------------------
variable "key_name" {
  description = "Existing EC2 key pair name"
  type        = string
  default     = "abc"
}

variable "db_username" {
  description = "RDS master username"
  type        = string
  default     = "admin"
}

variable "db_password" {
  description = "RDS master password"
  type        = string
  sensitive   = true
  default     = "SecurePass123!"
}

# -------------------
# Latest Amazon Linux 2023 AMI
# -------------------
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

# -------------------
# VPC
# -------------------
resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "hospital-vpc"
  }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "us-east-1a"
  map_public_ip_on_launch = true

  tags = {
    Name = "hospital-public-subnet"
  }
}

resource "aws_subnet" "private1" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.4.0/24"
  availability_zone = "us-east-1a"

  tags = {
    Name = "hospital-private-subnet-1"
  }
}

resource "aws_subnet" "private2" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.5.0/24"
  availability_zone = "us-east-1b"

  tags = {
    Name = "hospital-private-subnet-2"
  }
}

# -------------------
# Internet Gateway
# -------------------
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "hospital-igw"
  }
}

# -------------------
# Route Table
# -------------------
resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "hospital-public-rt"
  }
}

resource "aws_route_table_association" "public_assoc" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public_rt.id
}

# -------------------
# Security Group for EC2
# -------------------
resource "aws_security_group" "ec2_sg" {
  name        = "hospital-ec2-sg"
  description = "Allow SSH, HTTP and Node app"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Node App"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "hospital-ec2-sg"
  }
}

# -------------------
# Security Group for RDS
# -------------------
resource "aws_security_group" "rds_sg" {
  name        = "hospital-rds-sg"
  description = "Allow MySQL only from EC2 SG"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "MySQL from EC2"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.ec2_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "hospital-rds-sg"
  }
}

# -------------------
# DB Subnet Group
# -------------------
resource "aws_db_subnet_group" "rds_subnet_group" {
  name       = "hospital-db-subnet-group"
  subnet_ids = [aws_subnet.private1.id, aws_subnet.private2.id]

  tags = {
    Name = "hospital-db-subnet-group"
  }
}

# -------------------
# RDS MySQL
# -------------------
resource "aws_db_instance" "hospital_db" {
  identifier                     = "hospital-db"
  allocated_storage              = 20
  storage_type                   = "gp3"
  engine                         = "mysql"
  instance_class                 = "db.t3.micro"
  db_name                        = "hospitaldb"
  username                       = var.db_username
  password                       = var.db_password
  publicly_accessible            = false
  db_subnet_group_name           = aws_db_subnet_group.rds_subnet_group.name
  vpc_security_group_ids         = [aws_security_group.rds_sg.id]
  skip_final_snapshot            = true
  backup_retention_period        = 0
  multi_az                       = false
  auto_minor_version_upgrade     = true
  deletion_protection            = false

  tags = {
    Name = "hospital-rds"
  }
}

# -------------------
# EC2 Instance
# -------------------
resource "aws_instance" "hospital_server" {
  ami                         = data.aws_ami.amazon_linux.id
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.ec2_sg.id]
  associate_public_ip_address = true
  key_name                    = var.key_name

  user_data_replace_on_change = true

  user_data = <<-EOF
#!/bin/bash
set -euxo pipefail

dnf update -y
dnf install -y git nodejs mariadb105

mkdir -p /home/ec2-user/hospital-app
cd /home/ec2-user/hospital-app

cat > package.json <<'PKG'
{
  "name": "hospital-app",
  "version": "1.0.0",
  "main": "server.js",
  "scripts": {
    "start": "node server.js"
  },
  "dependencies": {
    "express": "^4.19.2",
    "mysql2": "^3.11.0"
  }
}
PKG

npm install

cat > server.js <<'NODE'
const express = require('express');
const mysql = require('mysql2/promise');

const app = express();
const PORT = 3000;

app.use(express.urlencoded({ extended: true }));
app.use(express.json());

const dbConfig = {
  host: "${aws_db_instance.hospital_db.address}",
  user: "${var.db_username}",
  password: "${var.db_password}",
  database: "hospitaldb"
};

async function waitForDb(maxRetries = 30, delayMs = 10000) {
  for (let i = 1; i <= maxRetries; i++) {
    try {
      const connection = await mysql.createConnection(dbConfig);
      await connection.execute(`
        CREATE TABLE IF NOT EXISTS appointments (
          id INT AUTO_INCREMENT PRIMARY KEY,
          name VARCHAR(255) NOT NULL,
          phone VARCHAR(20) NOT NULL,
          appointment_date DATE NOT NULL,
          appointment_time VARCHAR(50) NOT NULL,
          department VARCHAR(100) NOT NULL,
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )
      `);
      await connection.end();
      console.log("Database ready");
      return;
    } catch (err) {
      console.log("Waiting for DB... attempt " + i);
      if (i === maxRetries) throw err;
      await new Promise(resolve => setTimeout(resolve, delayMs));
    }
  }
}

app.get('/', (req, res) => {
  res.send(`
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Hospital Appointment System</title>
  <style>
    body {
      font-family: Arial, sans-serif;
      background: linear-gradient(135deg, #667eea, #764ba2);
      margin: 0;
      padding: 20px;
    }
    .container {
      max-width: 700px;
      margin: auto;
      background: white;
      padding: 30px;
      border-radius: 20px;
      box-shadow: 0 10px 30px rgba(0,0,0,0.2);
    }
    h1 { text-align: center; color: #333; }
    input, select, button {
      width: 100%;
      padding: 12px;
      margin-top: 10px;
      margin-bottom: 20px;
      border-radius: 10px;
      border: 1px solid #ccc;
      font-size: 16px;
      box-sizing: border-box;
    }
    button {
      background: #28a745;
      color: white;
      border: none;
      cursor: pointer;
    }
    button:hover { background: #218838; }
  </style>
</head>
<body>
  <div class="container">
    <h1>Hospital Appointment Form</h1>
    <form method="POST" action="/submit">
      <label>Full Name</label>
      <input type="text" name="name" required>

      <label>Phone Number</label>
      <input type="text" name="phone" required>

      <label>Appointment Date</label>
      <input type="date" name="appointment_date" required>

      <label>Preferred Time</label>
      <select name="appointment_time" required>
        <option value="">Select time</option>
        <option>09:00 AM - 10:00 AM</option>
        <option>10:00 AM - 11:00 AM</option>
        <option>11:00 AM - 12:00 PM</option>
        <option>02:00 PM - 03:00 PM</option>
        <option>03:00 PM - 04:00 PM</option>
        <option>04:00 PM - 05:00 PM</option>
      </select>

      <label>Department</label>
      <select name="department" required>
        <option value="">Select department</option>
        <option>Cardiology</option>
        <option>Neurology</option>
        <option>Orthopedics</option>
        <option>Dentistry</option>
        <option>General Medicine</option>
        <option>Pediatrics</option>
        <option>Gynecology</option>
      </select>

      <button type="submit">Book Appointment</button>
    </form>
  </div>
</body>
</html>
  `);
});

app.post('/submit', async (req, res) => {
  const { name, phone, appointment_date, appointment_time, department } = req.body;

  try {
    const connection = await mysql.createConnection(dbConfig);
    await connection.execute(
      'INSERT INTO appointments (name, phone, appointment_date, appointment_time, department) VALUES (?, ?, ?, ?, ?)',
      [name, phone, appointment_date, appointment_time, department]
    );
    await connection.end();

    res.send(`
      <html>
      <head>
        <title>Success</title>
        <style>
          body { font-family: Arial; background: #f4f4f4; text-align: center; padding: 50px; }
          .box { background: white; padding: 30px; border-radius: 15px; max-width: 500px; margin: auto; box-shadow: 0 5px 20px rgba(0,0,0,0.15); }
          a { display: inline-block; margin-top: 20px; text-decoration: none; color: white; background: #28a745; padding: 12px 20px; border-radius: 10px; }
        </style>
      </head>
      <body>
        <div class="box">
          <h2>Appointment Booked Successfully</h2>
          <p>Your appointment data has been stored in RDS MySQL.</p>
          <a href="/">Go Back</a>
        </div>
      </body>
      </html>
    `);
  } catch (err) {
    console.error("Insert failed:", err);
    res.status(500).send("Database insert failed");
  }
});

app.listen(PORT, '0.0.0.0', async () => {
  console.log("Server running on port " + PORT);
  try {
    await waitForDb();
  } catch (err) {
    console.error("DB init failed:", err);
  }
});
NODE

cat > /etc/systemd/system/hospital-app.service <<'SERVICE'
[Unit]
Description=Hospital Node.js App
After=network.target

[Service]
Type=simple
WorkingDirectory=/home/ec2-user/hospital-app
ExecStart=/usr/bin/node /home/ec2-user/hospital-app/server.js
Restart=always
RestartSec=5
User=ec2-user
Environment=NODE_ENV=production

[Install]
WantedBy=multi-user.target
SERVICE

chown -R ec2-user:ec2-user /home/ec2-user/hospital-app

systemctl daemon-reload
systemctl enable hospital-app
systemctl restart hospital-app
EOF

  tags = {
    Name = "hospital-web-server"
  }

  depends_on = [aws_db_instance.hospital_db]
}

# -------------------
# Outputs
# -------------------
output "website_url" {
  value = "http://${aws_instance.hospital_server.public_ip}:3000"
}

output "ec2_public_ip" {
  value = aws_instance.hospital_server.public_ip
}

output "rds_endpoint" {
  value = aws_db_instance.hospital_db.address
}