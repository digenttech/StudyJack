import mongoose from 'mongoose';
import { env } from './env.js';
import { mongoDb } from '../utils/mongoAdapter.js';

// Export Mongoose-backed DB client so every route runs natively on MongoDB (no Prisma/PostgreSQL)
export const prisma = mongoDb;
export const db = mongoDb;

export const connectDB = async (retries = 3) => {
  const uri = env.mongodbUri;
  if (!uri) {
    throw new Error('MONGODB_URI is missing in environment variables');
  }

  for (let attempt = 1; attempt <= retries; attempt += 1) {
    try {
      await mongoose.connect(uri, {
        serverSelectionTimeoutMS: 12000,
        maxPoolSize: 20,
        minPoolSize: 2,
      });
      console.log(`MongoDB connected: ${mongoose.connection.name}`);
      return;
    } catch (err) {
      if (attempt === retries) throw err;
      console.warn(`MongoDB connection attempt ${attempt} failed (${err.code || err.message}); retrying...`);
      await new Promise((r) => setTimeout(r, 2500));
    }
  }
};
