import {
  IsString,
  IsOptional,
  IsPhoneNumber,
  IsEmail,
  MinLength,
} from "class-validator";

export class RegisterDto {
  @IsPhoneNumber()
  phone: string;

  @IsOptional()
  @IsEmail()
  email?: string;

  @IsOptional()
  @IsString()
  @MinLength(8)
  password?: string;
}
