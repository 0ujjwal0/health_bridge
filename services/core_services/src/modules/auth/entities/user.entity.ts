import {
  Entity,
  Column,
  PrimaryGeneratedColumn,
  CreateDateColumn,
  UpdateDateColumn,
} from "typeorm";

@Entity({ schema: "core", name: "users" })
export class User {
  @PrimaryGeneratedColumn("uuid")
  id: string;

  @Column({ unique: true, length: 15 })
  phone: string;

  @Column({ unique: true, nullable: true })
  email: string;

  @Column({ nullable: true, select: false }) // don't expose password hash by default
  passwordHash: string;

  @Column({ nullable: true })
  fullName: string;

  @Column({ type: "date", nullable: true })
  dateOfBirth: string;

  @Column({ nullable: true, length: 20 })
  gender: string;

  @Column({ nullable: true, length: 5 })
  bloodGroup: string;

  @Column("text", { array: true, default: [] })
  allergies: string[];

  @Column("text", { array: true, default: [] })
  chronicConditions: string[];

  @Column("text", { array: true, default: [] })
  currentMedications: string[];

  @CreateDateColumn()
  createdAt: Date;

  @UpdateDateColumn()
  updatedAt: Date;

  @Column({ default: true })
  isActive: boolean;
}
