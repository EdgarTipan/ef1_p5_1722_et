provider "aws" {
  region = "us-east-1"
}

/*En el user_data luego de desplegar la página web, ejecute el siguiente comando:
sed -i "s/HOSTNAME/$(hostname)/g" /var/www/html/index.html
Esto debido a que el index.html de la página web, espera el valor de la variable HOSTNAME

https://github.com/edison-89/app-web-cloud.git*/

// Security Group EC2
resource "aws_security_group" "mi-sg-ec2" {
  name        = "mi-security-group-terraform-ec2"
  description = "Security Group para las instancias de Terraform"
  vpc_id      = "vpc-00a236095923f1d29"
}

// Security Group ELB

resource "aws_security_group" "mi-sg-elb" {
  name        = "mi-security-group-terraform-elb"
  description = "Security Group para el balanceador"
  vpc_id      = "vpc-00a236095923f1d29"
}

// Reglas de entrada EC2
resource "aws_vpc_security_group_ingress_rule" "regla-entrada-ec2" {
  security_group_id = aws_security_group.mi-sg-ec2.id
  referenced_security_group_id = aws_security_group.mi-sg-elb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

// Reglas de salida EC2
resource "aws_vpc_security_group_egress_rule" "reglas-salida-ec2" {
  security_group_id = aws_security_group.mi-sg-ec2.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

// Reglas de entrada ELB
resource "aws_vpc_security_group_ingress_rule" "regla-entrada-elb" {
  security_group_id = aws_security_group.mi-sg-elb.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

// Reglas de salida ELB
resource "aws_vpc_security_group_egress_rule" "regla-salida-elb" {
  security_group_id = aws_security_group.mi-sg-elb.id
  referenced_security_group_id = aws_security_group.mi-sg-ec2.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

// Instancias EC2
resource "aws_instance" "mi-instancia-ec2" {
ami                    = "ami-03131b864b200af53"
  instance_type          = "t2.micro"
  key_name               = "mi-par-claves-elb"
  count                  = 3
  vpc_security_group_ids = [aws_security_group.mi-sg-ec2.id]
  user_data              = <<-USERDATA

  #!/bin/bash
  dnf update -y

  dnf install -y httpd

  dnf install -y git

  systemctl enable --now httpd

  git clone https://github.com/edison-89/app-web-cloud.git /var

  cp -r /var/app-web-cloud/. /var/www/html/index.html

  sed -i "s/HOSTNAME/$(hostname)/g" /var/www/html/index.html

  echo "<html><body><h1>OK</h1></body></html>" > /var/www/html/health.html
USERDATA

  tags = {
    Name = "mi-instancia-ec2-${count.index + 1}"
  }

}

// Balanceador
resource "aws_alb" "mi-alb" {
    name = "mi-alb-terraform"
  internal           = false
  load_balancer_type = "application"
  ip_address_type    = "ipv4"
  security_groups    = [aws_security_group.mi-sg-elb.id]
  subnets = ["subnet-0f0520ca9b9a6c8c8", 
  "subnet-0c16cff5495540e03", 
  "subnet-000180bcd268f7320", 
  "subnet-07d46d0f7c0871121", 
  "subnet-05dd9cb3b3d7c5794", 
  "subnet-0885f52e4b619e945"]

  tags = {
    Name = "mi-alb-terraform"
  }
}

// Listener
resource "aws_lb_listener" "mi-listener" {
  load_balancer_arn = aws_alb.mi-alb.arn
  port     = 80
  protocol = "HTTP"
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.mi-target-group.arn
  }
}

// Target group
resource "aws_lb_target_group" "mi-target-group" {
  name                          = "mi-target-group-terraform"
  port                          = 80 
  protocol                      = "HTTP"
  protocol_version              = "HTTP1"
  target_type                   = "instance"
  vpc_id                        = "vpc-00a236095923f1d29"
  load_balancing_algorithm_type = "round_robin"
  health_check {
    enabled = true
    protocol            = "HTTP"
    port                = 80
    path                = "/health.html"
    interval            = 30
    timeout             = 5 
    healthy_threshold   = 2
    unhealthy_threshold = 2  
    matcher             = "200" 
  }
  tags = {
    Name = "mi-target-group-terraform"
  }
}

// Target Group Attatchment
resource "aws_lb_target_group_attachment" "mi-target-group-attachment" {
    count = 3
  target_group_arn = aws_lb_target_group.mi-target-group.arn
  target_id = aws_instance.mi-instancia-ec2[count.index].id  
  port = 80
}