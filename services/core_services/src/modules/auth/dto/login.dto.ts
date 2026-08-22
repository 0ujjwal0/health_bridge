import { IsString, IsOptional, IsPhoneNumber, IsEmail } from "class-validator";

export class LoginDto {
  @IsOptional()
  @IsPhoneNumber()
  phone?: string;

  @IsOptional()
  @IsEmail()
  email?: string;

  @IsOptional()
  @IsString()
  otp?: string;

  @IsOptional()
  @IsString()
  password?: string;
}
