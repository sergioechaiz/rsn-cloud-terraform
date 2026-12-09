# ==================================================
# RSN-Cloud - Infraestructura de red
# ==================================================

# --------------------------------------------------
# 1. Virtual Private Cloud (VPC)
# --------------------------------------------------

resource "aws_vpc" "main" {
  cidr_block           = "10.20.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "RSN-Net"
  }
}

# --------------------------------------------------
# 2. Subredes públicas
# --------------------------------------------------

resource "aws_subnet" "public" {
  for_each = local.zones

  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value.public_cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = false

  tags = {
    Name = "Publica-${each.key}"
    Tier = "Public"
  }
}

# --------------------------------------------------
# 3. Subredes privadas de aplicación
# --------------------------------------------------

resource "aws_subnet" "app" {
  for_each = local.zones

  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value.app_cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = false

  tags = {
    Name = "App-Privada-${each.key}"
    Tier = "Application"
  }
}

# --------------------------------------------------
# 4. Subredes privadas de persistencia
# --------------------------------------------------

resource "aws_subnet" "db" {
  for_each = local.zones

  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value.db_cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = false

  tags = {
    Name = "DB-Privada-${each.key}"
    Tier = "Database"
  }
}

# --------------------------------------------------
# 5. Internet Gateway
# --------------------------------------------------

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "RSN-IGW"
  }
}

# --------------------------------------------------
# 6. Tabla de rutas pública
# --------------------------------------------------

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "RSN-RT-Public"
  }
}

# Ruta predeterminada hacia Internet Gateway

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

# Asociación de las dos subredes públicas

resource "aws_route_table_association" "public" {
  for_each = local.zones

  subnet_id      = aws_subnet.public[each.key].id
  route_table_id = aws_route_table.public.id
}

# --------------------------------------------------
# 7. Elastic IP para NAT Gateway
# --------------------------------------------------

resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "RSN-EIP-A"
  }
}

# --------------------------------------------------
# 8. NAT Gateway público zonal
# --------------------------------------------------

resource "aws_nat_gateway" "main" {
  connectivity_type = "public"
  allocation_id     = aws_eip.nat.id
  subnet_id         = aws_subnet.public["A"].id

  tags = {
    Name = "RSN-NAT-A"
  }

  # Dependencias explícitas de conectividad pública
  depends_on = [
    aws_internet_gateway.main,
    aws_route.public_internet,
    aws_route_table_association.public
  ]
}

# --------------------------------------------------
# 9. Tabla de rutas de aplicación
# --------------------------------------------------

resource "aws_route_table" "app" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "RSN-RT-App"
  }
}

# Ruta predeterminada hacia NAT Gateway

resource "aws_route" "app_internet" {
  route_table_id         = aws_route_table.app.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.main.id
}

# Asociación de las subredes privadas de aplicación

resource "aws_route_table_association" "app" {
  for_each = local.zones

  subnet_id      = aws_subnet.app[each.key].id
  route_table_id = aws_route_table.app.id
}

# --------------------------------------------------
# 10. Tabla de rutas de persistencia
# --------------------------------------------------

resource "aws_route_table" "db" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "RSN-RT-DB"
  }
}

# Asociación de las subredes privadas de persistencia
# No se define ninguna ruta predeterminada a Internet.

resource "aws_route_table_association" "db" {
  for_each = local.zones

  subnet_id      = aws_subnet.db[each.key].id
  route_table_id = aws_route_table.db.id
}