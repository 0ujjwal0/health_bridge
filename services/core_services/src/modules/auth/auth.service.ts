import {
  Injectable,
  UnauthorizedException,
  BadRequestException,
} from "@nestjs/common";
import { JwtService } from "@nestjs/jwt";
import { InjectRepository } from "@nestjs/typeorm";
import { Repository } from "typeorm";
import * as bcrypt from "bcrypt";
import * as crypto from "crypto";
import { User } from "./entities/user.entity";
import { RefreshToken } from "./entities/refresh-token.entity";
import { RegisterDto } from "./dto/register.dto";
import { LoginDto } from "./dto/login.dto";
import { VerifyOtpDto } from "./dto/verify-otp.dto";
import { RefreshTokenDto } from "./dto/refresh-token.dto";
import { v4 as uuidv4 } from "uuid";

@Injectable()
export class AuthService {
  constructor(
    @InjectRepository(User)
    private userRepository: Repository<User>,
    @InjectRepository(RefreshToken)
    private refreshTokenRepository: Repository<RefreshToken>,
    private jwtService: JwtService,
  ) {}

  // For MVP, we use an in-memory OTP store. Replace with Redis in production.
  private otpStore = new Map<string, { otp: string; expiresAt: Date }>();

  async register(dto: RegisterDto) {
    const existing = await this.userRepository.findOne({
      where: { phone: dto.phone },
    });
    if (existing) {
      throw new BadRequestException("User with this phone already exists");
    }

    let passwordHash: string | undefined;
    if (dto.password) {
      passwordHash = await bcrypt.hash(dto.password, 10);
    }

    const user = this.userRepository.create({
      phone: dto.phone,
      email: dto.email,
      passwordHash,
    });
    await this.userRepository.save(user);

    // Generate OTP for verification (replace with SMS service later)
    const otp = this.generateOtp();
    this.otpStore.set(dto.phone, {
      otp,
      expiresAt: new Date(Date.now() + 5 * 60 * 1000),
    });
    console.log(`OTP for ${dto.phone}: ${otp}`); // TODO: send via SMS

    return { userId: user.id, message: "OTP sent" };
  }

  async verifyOtp(dto: VerifyOtpDto) {
    const record = this.otpStore.get(dto.phone);
    if (!record || record.expiresAt < new Date() || record.otp !== dto.otp) {
      throw new UnauthorizedException("Invalid or expired OTP");
    }
    this.otpStore.delete(dto.phone);

    const user = await this.userRepository.findOne({
      where: { phone: dto.phone },
    });
    if (!user) {
      throw new UnauthorizedException("User not found");
    }

    return this.generateTokens(user);
  }

  async login(dto: LoginDto) {
    if (dto.phone && dto.otp) {
      return this.verifyOtp({ phone: dto.phone, otp: dto.otp });
    }

    if (dto.email && dto.password) {
      const user = await this.userRepository
        .createQueryBuilder("user")
        .addSelect("user.passwordHash")
        .where("user.email = :email", { email: dto.email })
        .getOne();

      if (!user || !user.passwordHash) {
        throw new UnauthorizedException("Invalid credentials");
      }

      const valid = await bcrypt.compare(dto.password, user.passwordHash);
      if (!valid) {
        throw new UnauthorizedException("Invalid credentials");
      }

      return this.generateTokens(user);
    }
  }

  async refresh(dto: RefreshTokenDto) {
    const tokenHash = crypto
      .createHash("sha256")
      .update(dto.refreshToken)
      .digest("hex");

    const token = await this.refreshTokenRepository.findOne({
      where: { tokenHash },
    });

    if (!token || token.expiresAt < new Date()) {
      throw new UnauthorizedException("Invalid refresh token");
    }

    if (token.isRevoked) {
      // Reuse of revoked token detected → revoke entire token family
      await this.refreshTokenRepository.update(
        { familyId: token.familyId, isRevoked: false },
        { isRevoked: true, revokedAt: new Date() },
      );
      throw new UnauthorizedException("Token family compromised");
    }

    // Valid token: rotate it
    token.isRevoked = true;
    token.revokedAt = new Date();
    await this.refreshTokenRepository.save(token);

    const user = await this.userRepository.findOne({
      where: { id: token.userId },
    });
    if (!user) {
      throw new UnauthorizedException("User not found");
    }

    // Issue new tokens in the same family
    return this.generateTokens(user, token.familyId);
  }

  async logout(dto: RefreshTokenDto) {
    const tokenHash = crypto
      .createHash("sha256")
      .update(dto.refreshToken)
      .digest("hex");

    await this.refreshTokenRepository.update(
      { tokenHash },
      { isRevoked: true, revokedAt: new Date() },
    );

    return { message: "Logged out" };
  }

  private generateOtp(): string {
    return Math.floor(100000 + Math.random() * 900000).toString();
  }

  private async generateTokens(user: User, familyId?: string) {
    const accessTokenExpiresIn = parseInt(
      process.env.JWT_ACCESS_EXPIRES_IN || "900",
      10,
    );

    const accessToken = this.jwtService.sign(
      { sub: user.id, phone: user.phone },
      {
        secret: process.env.JWT_ACCESS_SECRET || "dev_access_secret",
        expiresIn: accessTokenExpiresIn,
      },
    );

    const refreshToken = uuidv4();
    const refreshTokenHash = crypto
      .createHash("sha256")
      .update(refreshToken)
      .digest("hex");
    const finalFamilyId = familyId || uuidv4();
    const expiresAt = new Date(
      Date.now() +
        parseInt(process.env.JWT_REFRESH_EXPIRES_IN || "2592000", 10) * 1000,
    );

    await this.refreshTokenRepository.save({
      userId: user.id,
      tokenHash: refreshTokenHash,
      familyId: finalFamilyId,
      expiresAt,
    });

    return {
      accessToken,
      refreshToken,
      expiresIn: accessTokenExpiresIn,
    };
  }
}
