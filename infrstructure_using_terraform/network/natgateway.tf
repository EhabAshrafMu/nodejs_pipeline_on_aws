resource "aws_eip" "nat_eip" {
  domain = "vpc"

  tags = {
    Name = "${var.project_tag}-nat-eip"
  }
}

resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat_eip.id
  subnet_id     = aws_subnet.public_subnet.id
  depends_on    = [aws_internet_gateway.my_internet_gateway]

  tags = {
    Name = "${var.project_tag}-nat"
  }
}
