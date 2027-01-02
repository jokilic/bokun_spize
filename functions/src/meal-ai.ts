/**
 * Generates compact localized meals from text and inline images with Gemini
 */

import {
  ApiError,
  type GenerateContentResponse,
  GoogleGenAI,
  MediaResolution,
  type Part,
} from "@google/genai";
import { createHash, randomUUID } from "node:crypto";
import { performance } from "node:perf_hooks";
import { getApp } from "firebase-admin/app";
import {
  type DocumentData,
  type DocumentReference,
  type DocumentSnapshot,
  type Firestore,
  getFirestore,
  Timestamp,
  type Transaction,
} from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { DateTime } from "luxon";
import * as logger from "firebase-functions/logger";
import { HttpsError } from "firebase-functions/v2/https";

import { type AISettings, DEFAULT_AI_SETTINGS, getMealSettings } from "./ai-remote-config.ts";
import { ACCOUNT_DELETION_JOBS } from "./account-deletion.ts";
import { getBackendErrorMessage } from "./error-messages.ts";
import { DEFAULT_TIMEZONE } from "./timezone.ts";
import { type AIModelName, AI_THINKING_LEVEL, generateWithAIRetry, getActiveAIModel } from "./ai-config.ts";

/** Localized text with a value for each supported app language */
export interface GeneratedLocalizedText {
  en: string;
  hr: string;
}

/** Nutrition data shared by generated meals and foods */
export interface GeneratedNutrition {
  calories: number;
  protein: number;
  carbs: number;
  fat: number;
}

/** One compact food item with shared values and localized text */
export interface GeneratedFood {
  name: GeneratedLocalizedText;
  emoji: string;
  color: string;
  quantity: number;
  unit: GeneratedLocalizedText;
  nutrition: GeneratedNutrition;
}

/** Shared category values for generated meal summaries */
export const MEAL_TYPES = [
  "balanced",
  "mixed",
  "highProtein",
  "highCarbs",
  "highUnsaturatedFat",
  "highFiber",
  "lowFiber",
  "fruitRich",
  "vegetableRich",
  "highSugar",
  "highSodium",
  "highSaturatedFat",
  "calorieDense",
  "alcoholicDrink",
  "caffeinatedDrink",
  "unsweetenedDrink",
  "sweetenedDrink",
  "sugarFreeDrink",
  "fruitJuice",
] as const;

export type MealType = typeof MEAL_TYPES[number];

/** Compact localized meal persisted directly in Firestore */
export interface GeneratedMeal {
  name: GeneratedLocalizedText;
  emoji: string;
  color: string;
  nutrition: GeneratedNutrition;
  foods: GeneratedFood[];
  mealSummary: GeneratedLocalizedText & { mealType: MealType | null };
}

/** Result of a successful model response */
export interface GeneratedMealResult {
  meal: GeneratedMeal;
  modelName: AIModelName;
}

/** Signals that the supplied photo has no recognizable food or drink */
export class NoFoodInImageError extends Error { }

/** Signals that the description does not identify any food or drink */
export class NoFoodInTextError extends Error { }

/** Identifies a model response validation failure without exposing generated content */
export class MealResponseError extends Error {
  constructor(
    readonly reason: "missing_response" | "invalid_field" | "invalid_shape" | "missing_foods",
    message: string,
    readonly field?: string,
  ) {
    super(message);
  }
}

/** Reports stable failure details without including user input or provider payloads */
export function getMealGenerationFailureDetails(error: unknown) {
  if (error instanceof MealResponseError) {
    return { reason: error.reason, field: error.field };
  }
  if (error instanceof ApiError) {
    return { reason: "provider_request_failed", httpStatus: error.status };
  }
  if (error instanceof SyntaxError) {
    return { reason: "invalid_json" };
  }
  if (error instanceof NoFoodInImageError) {
    return { reason: "no_food_in_image" };
  }
  if (error instanceof NoFoodInTextError) {
    return { reason: "no_food_in_text" };
  }
  return { reason: "unexpected_error", errorType: error instanceof Error ? error.name : "unknown" };
}

/** Optional inline image supplied by the callable client */
export interface InlineMealImage {
  buffer: Buffer;
  base64: string;
  contentType: "image/webp";
  blurHash: string | null;
}

/** Input passed directly to Gemini */
export interface MealGenerationInput {
  text: string | null;
  imageBase64: string | null;
  imageContentType: string | null;
}

/** Validated callable request fields */
export interface AIMealCallableInput {
  mealId: string;
  languageCode: "en" | "hr";
  image: InlineMealImage | null;
}

/** Transaction result used to coordinate requests and enforce the user quota */
export type AIMealGenerationClaim =
  | { status: "claimed"; text: string | null }
  | { status: "busy" }
  | { status: "not-ready" }
  | { status: "invalid-input" }
  | { status: "subscription-required" }
  | { status: "subscription-unavailable" }
  | { status: "rate-limited"; retryAtMillis: number; code: "RATE_LIMIT" | "INVALID_INPUT_COOLDOWN" };

/** Error codes persisted on a meal for the app to display */
export type AIMealErrorCode =
  | "GENERATION"
  | "NO_FOOD_IN_IMAGE"
  | "NO_FOOD_IN_TEXT"
  | "IMAGE_UPLOAD"
  | "DESCRIPTION_LIMIT"
  | "MISSING_INPUT"
  | "INVALID_INPUT_COOLDOWN"
  | "RATE_LIMIT";

/** Subscription access is checked only when a request reaches a free daily or weekly limit */
export type AIMealSubscriptionAccess = "unchecked" | "subscribed" | "free" | "unavailable";

/** Uploaded image information persisted with a generated meal */
export interface UploadedMealImage {
  storagePath: string;
  blurHash: string | null;
}

/** Result returned to the Flutter callable client */
export type AIMealCallableResult =
  | { success: true; pending: true }
  | {
    success: true;
    metrics: {
      model: GeneratedMealResult["modelName"];
      durationMs: number;
      backendDurationMs: number;
      foodCount: number;
    };
  }
  | { success: false; failureReason?: "validation" | "image_upload" | "persistence" };

/** General European bucket containing meal images and future app files */
export const APP_STORAGE_BUCKET = "bokun-spize-eu";

/** Global Vertex AI location supports the broadest Gemini model selection */
export const MEAL_AI_LOCATION = "global";

/** Inline images are already compressed to WebP by the Flutter app */
export const MEAL_IMAGE_CONTENT_TYPE = "image/webp";

/** Raw image limit leaves room below callable limits after Base64 encoding */
export const MAX_INLINE_MEAL_IMAGE_BYTES = 5 * 1024 * 1024;

/** Lease outlives the function timeout while allowing crashed jobs to recover */
export const AI_MEAL_GENERATION_LEASE_DURATION_MS = 10 * 60 * 1000;

/** Per-user AI meal generation limits */
export const AI_MEAL_ROLLING_WINDOW_MS = 60 * 1000;

/** Server-only collection containing claims, pending reservations, and completed outcomes */
export const WEEKLY_AI_MEAL_TRIGGERS_COLLECTION = "weeklyAIMealTriggers";
export const AI_MEAL_PENDING_DOCUMENT_ID = "pending";
export const AI_MEAL_SUCCESSFUL_DOCUMENT_ID = "successful";
export const AI_MEAL_FAILED_DOCUMENT_ID = "failed";
export const AI_MEAL_INVALID_DOCUMENT_ID = "invalid";

/** Holds a free slot while a request is running without consuming the allowance */
export type AIMealReservation = { mealId: string; claimedAt: Timestamp };

/** Guides meal extraction, nutrition estimates, and classification */
export const MEAL_SYSTEM_INSTRUCTION = `
Extract what the user ate or drank from the image, text (in any language), or both.

If an attached image is unrelated or shows no recognizable food, drink, or edible ingredient, return only {"status":"no_food_in_image"}, even if the text describes food. When there is no attached image and the text does not identify any food or drink, return only {"status":"no_food_in_text"}. Otherwise return status "meal" with the extracted items and nutrition in the meal object. Include every identified drink, including zero-calorie drinks. Estimate unclear portions and use typical nutrition values when needed.

Write equivalent English and Croatian assessments in mealSummary, each with 1-3 short sentences and at most 500 characters. It doesn't have to be literal translation from other language, modify so it fits the relevant language, but the idea is to mostly say the same.

Assess the whole meal using its foods, portions, and estimated nutrition. Give nutritional advice if you think it is necessary. Otherwise, offer simple praise or a similar brief acknowledgment. Keep standard unit symbols such as g and ml.

Choose one mealType for the whole entry based on ingredients, portions, and estimated nutrition. Use null for insufficient information and mixed when enough is known but nothing stands out.

When food is present, consider accompanying drinks as part of the meal but never use a drink category. Prefer balanced for well-rounded meals. Otherwise choose the most distinctive supported trait:
- balanced: varied meal with protein, fiber-rich foods, and other nutrients
- highProtein: protein stands out, such as eggs or cottage cheese
- highCarbs: starches such as pasta, rice, or bread dominate and no more specific trait stands out
- highUnsaturatedFat: unsaturated fats stand out, such as in almonds, avocado, or olive oil
- highFiber: fiber stands out from substantial portions of foods such as beans or whole grains
- lowFiber: a substantial meal is notably short on fiber sources. Do not penalize individual foods for naturally lacking fiber
- fruitRich: whole fruit dominates, even a single banana. Prefer this over highSugar or highCarbs for whole fruit
- vegetableRich: vegetables dominate, such as grilled vegetables or a mixed green salad
- highSugar: sugar stands out, such as in a glazed doughnut
- highSodium: ingredients and portions indicate notably high sodium, such as cured ham
- highSaturatedFat: saturated fat stands out. Total fat alone cannot establish either fat category
- calorieDense: unusually high calories for the weight of the food, such as a rich pastry. A large portion alone is insufficient

For drink-only entries choose the first applicable type below. If none applies, consider the nutritional traits above, such as fruitRich for a whole-fruit smoothie:
- alcoholicDrink: alcohol defines the entry, including sweet cocktails
- highProtein: protein stands out, including protein shakes
- caffeinatedDrink: caffeine defines the drink, such as coffee, caffeinated tea, or energy drinks, even when sweetened. Incidental caffeine in cola does not qualify
- fruitJuice: 100% fruit juice dominates
- sugarFreeDrink: sweetened without sugar, such as zero-sugar cola
- sweetenedDrink: sweetened with sugar, such as regular cola or sweetened lemonade
- unsweetenedDrink: plain, unsweetened drinks such as water, sparkling water, or herbal tea
`.trim();

/** Reusable schema for one English and Croatian text pair */
export const LOCALIZED_TEXT_RESPONSE_SCHEMA: Record<string, unknown> = {
  type: "object",
  propertyOrdering: ["en", "hr"],
  required: ["en", "hr"],
  additionalProperties: false,
  properties: {
    en: { type: "string", description: "English value" },
    hr: { type: "string", description: "Croatian value" },
  },
};

/** Reusable schema for nutrition values */
export const NUTRITION_RESPONSE_SCHEMA: Record<string, unknown> = {
  type: "object",
  propertyOrdering: ["calories", "protein", "carbs", "fat"],
  required: ["calories", "protein", "carbs", "fat"],
  additionalProperties: false,
  properties: {
    calories: { type: "number", description: "Calories in kcal" },
    protein: { type: "number", description: "Protein in g" },
    carbs: { type: "number", description: "Carbs in g" },
    fat: { type: "number", description: "Fat in g" },
  },
};

/** Structured response schema for one compact bilingual meal */
export const MEAL_RESPONSE_SCHEMA: Record<string, unknown> = {
  type: "object",
  title: "Meal",
  propertyOrdering: ["name", "emoji", "color", "nutrition", "foods", "mealSummary"],
  required: ["name", "emoji", "color", "nutrition", "foods", "mealSummary"],
  additionalProperties: false,
  properties: {
    name: {
      ...LOCALIZED_TEXT_RESPONSE_SCHEMA,
      description: "Meal name in English and Croatian",
    },
    emoji: {
      type: "string",
      description: "Only one emoji best describing the meal",
    },
    color: {
      type: "string",
      description: "Color best describing the meal in hex format such as #FF0000",
    },
    nutrition: NUTRITION_RESPONSE_SCHEMA,
    foods: {
      type: "array",
      description: "Foods in the meal",
      items: {
        type: "object",
        propertyOrdering: ["name", "emoji", "color", "quantity", "unit", "nutrition"],
        required: ["name", "emoji", "color", "quantity", "unit", "nutrition"],
        additionalProperties: false,
        properties: {
          name: {
            ...LOCALIZED_TEXT_RESPONSE_SCHEMA,
            description: "Food name in English and Croatian",
          },
          emoji: {
            type: "string",
            description: "Only one emoji best describing the food",
          },
          color: {
            type: "string",
            description: "Color best describing the food in hex format such as #FF0000",
          },
          quantity: { type: "number", description: "Quantity of food" },
          unit: {
            ...LOCALIZED_TEXT_RESPONSE_SCHEMA,
            description: "Food unit in English and Croatian while preserving standard symbols",
          },
          nutrition: NUTRITION_RESPONSE_SCHEMA,
        },
      },
    },
    mealSummary: {
      ...LOCALIZED_TEXT_RESPONSE_SCHEMA,
      propertyOrdering: ["en", "hr", "mealType"],
      required: ["en", "hr", "mealType"],
      properties: {
        en: { type: "string", description: "English assessment" },
        hr: { type: "string", description: "Croatian assessment" },
        mealType: {
          anyOf: [
            { type: "string", enum: MEAL_TYPES },
            { type: "null" },
          ],
        },
      },
      description: "Equivalent nutritional assessments in English and Croatian, each using 1-3 short sentences and at most 500 characters",
    },
  },
};

/** Limits Gemini's classification to the input supplied with the request */
export function getMealGenerationResponseSchema(hasImage: boolean): Record<string, unknown> {
  return {
    type: "object",
    propertyOrdering: ["status", "meal"],
    required: ["status"],
    additionalProperties: false,
    properties: {
      status: { type: "string", enum: ["meal", hasImage ? "no_food_in_image" : "no_food_in_text"] },
      meal: MEAL_RESPONSE_SCHEMA,
    },
  };
}

/** Returns a record only for non-array object values */
export function asRecord(value: unknown): Record<string, unknown> | null {
  return typeof value === "object" && value !== null && !Array.isArray(value) ?
    value as Record<string, unknown> :
    null;
}

/** Parses one finite nonnegative numeric response property */
export function parseGeneratedNumber(value: unknown, propertyName: string): number {
  if (typeof value !== "number" || !Number.isFinite(value) || value < 0) {
    throw new MealResponseError("invalid_field", `AI returned invalid ${propertyName}`, propertyName);
  }

  return value;
}

/** Parses one required bounded nonblank string response property */
export function parseGeneratedString(
  value: unknown,
  propertyName: string,
  maximumLength: number,
): string {
  if (
    typeof value !== "string" ||
    value.trim().length === 0 ||
    value.trim().length > maximumLength
  ) {
    throw new MealResponseError("invalid_field", `AI returned invalid ${propertyName}`, propertyName);
  }

  return value.trim();
}

/** Parses one complete English and Croatian text pair */
export function parseGeneratedLocalizedText(
  value: unknown,
  propertyName: string,
  maximumLength: number,
): GeneratedLocalizedText {
  const localizedText = asRecord(value);

  if (localizedText === null) {
    throw new MealResponseError("invalid_field", `AI returned invalid localized ${propertyName}`, propertyName);
  }

  return {
    en: parseGeneratedString(localizedText.en, `English ${propertyName}`, maximumLength),
    hr: parseGeneratedString(localizedText.hr, `Croatian ${propertyName}`, maximumLength),
  };
}

/** Parses a color that the Flutter meal parser can safely decode */
export function parseGeneratedColor(value: unknown, propertyName: string): string {
  const color = parseGeneratedString(value, propertyName, 7);

  if (!/^#[0-9a-fA-F]{6}$/.test(color)) {
    throw new MealResponseError("invalid_field", `AI returned invalid ${propertyName}`, propertyName);
  }

  return color;
}

/** Parses and validates generated nutrition */
export function parseGeneratedNutrition(value: unknown): GeneratedNutrition {
  const nutrition = asRecord(value);

  if (nutrition === null) {
    throw new MealResponseError("invalid_shape", "AI returned invalid nutrition", "nutrition");
  }

  return {
    calories: parseGeneratedNumber(nutrition.calories, "calories"),
    protein: parseGeneratedNumber(nutrition.protein, "protein"),
    carbs: parseGeneratedNumber(nutrition.carbs, "carbs"),
    fat: parseGeneratedNumber(nutrition.fat, "fat"),
  };
}

/** Parses and validates one compact generated food */
export function parseGeneratedFood(value: unknown): GeneratedFood {
  const food = asRecord(value);

  if (food === null) {
    throw new MealResponseError("invalid_shape", "AI returned invalid food data", "food data");
  }

  return {
    name: parseGeneratedLocalizedText(food.name, "food name", 500),
    emoji: parseGeneratedString(food.emoji, "food emoji", 32),
    color: parseGeneratedColor(food.color, "food color"),
    quantity: parseGeneratedNumber(food.quantity, "food quantity"),
    unit: parseGeneratedLocalizedText(food.unit, "food unit", 100),
    nutrition: parseGeneratedNutrition(food.nutrition),
  };
}

/** Parses and validates one compact Gemini meal response */
export function parseGeneratedMeal(text: string | undefined, hasImage: boolean): GeneratedMeal {
  if (text === undefined) {
    throw new MealResponseError("missing_response", "AI returned no meal data");
  }

  const response = asRecord(JSON.parse(text));
  if (hasImage && response?.status === "no_food_in_image") {
    throw new NoFoodInImageError("Meal photo contains no recognizable food or drink");
  }
  if (!hasImage && response?.status === "no_food_in_text") {
    throw new NoFoodInTextError("Meal description does not identify any food or drink");
  }

  const meal = response?.status === "meal" ? asRecord(response.meal) : null;

  if (meal === null || !Array.isArray(meal.foods) || meal.foods.length > 100) {
    throw new MealResponseError("invalid_shape", "AI returned invalid meal data", "meal data");
  }

  const summary = parseGeneratedLocalizedText(meal.mealSummary, "meal summary", 500);
  const rawMealType = asRecord(meal.mealSummary)?.mealType;
  const mealType = rawMealType === null ? null : MEAL_TYPES.find((type) => type === rawMealType);

  if (mealType === undefined) {
    throw new MealResponseError("invalid_field", "AI returned invalid meal type", "mealSummary.mealType");
  }

  return {
    name: parseGeneratedLocalizedText(meal.name, "meal name", 500),
    emoji: parseGeneratedString(meal.emoji, "meal emoji", 32),
    color: parseGeneratedColor(meal.color, "meal color"),
    nutrition: parseGeneratedNutrition(meal.nutrition),
    foods: meal.foods.map(parseGeneratedFood),
    mealSummary: { ...summary, mealType },
  };
}

/** Resolves the Google Cloud project in deployed and emulator environments */
export function getMealAIProjectId(): string | undefined {
  return getApp().options.projectId ??
    process.env.GOOGLE_CLOUD_PROJECT ??
    process.env.GCLOUD_PROJECT;
}

/** Builds multimodal Gemini content from text and optional inline WebP data */
export function buildMealContentParts(input: MealGenerationInput, descriptionLimit = DEFAULT_AI_SETTINGS.ai_meal_max_description_length): Part[] {
  const parts: Part[] = [];

  if (input.text !== null && input.text.length > 0) {
    if (input.text.length > descriptionLimit) {
      throw new Error("AI meal description exceeds the maximum length");
    }

    parts.push({ text: input.text });
  }

  if (input.imageBase64 !== null && input.imageContentType !== null) {
    parts.push({
      inlineData: {
        mimeType: input.imageContentType,
        data: input.imageBase64,
      },
    });
  }

  if (parts.length === 0) {
    throw new Error("Meal generation requires text or an image");
  }

  return parts;
}

/** Creates a client for the project's global Gemini endpoint */
export function createMealAIClient(): GoogleGenAI {
  const project = getMealAIProjectId();

  if (project === undefined) {
    throw new Error("Firebase project ID is unavailable for meal generation");
  }

  return new GoogleGenAI({
    enterprise: true,
    project,
    location: MEAL_AI_LOCATION,
  });
}

/** Requests and validates one Gemini response, recording usage before discarding it */
export async function generateMealWithModel(
  models: Pick<GoogleGenAI["models"], "generateContent">,
  model: AIModelName,
  input: MealGenerationInput,
  settings: AISettings = DEFAULT_AI_SETTINGS,
): Promise<GeneratedMealResult> {
  const parts = buildMealContentParts(input, settings.ai_meal_max_description_length);
  const hasImage = parts.some((part) => part.inlineData !== undefined);
  const start = Date.now();
  let response: GenerateContentResponse | undefined;
  let outcome = "success";
  let failureDetails: ReturnType<typeof getMealGenerationFailureDetails> | undefined;

  try {
    response = await models.generateContent({
      model,
      contents: [{ role: "user", parts }],
      config: {
        httpOptions: { retryOptions: { attempts: 1 } },
        systemInstruction: MEAL_SYSTEM_INSTRUCTION,
        responseMimeType: "application/json",
        responseJsonSchema: getMealGenerationResponseSchema(hasImage),
        mediaResolution: MediaResolution.MEDIA_RESOLUTION_MEDIUM,
        thinkingConfig: { thinkingLevel: AI_THINKING_LEVEL },
        maxOutputTokens: settings.ai_meal_max_output_tokens,
      },
    });

    const meal = parseGeneratedMeal(response.text, hasImage);
    if (hasImage && meal.foods.length === 0) {
      throw new MealResponseError("missing_foods", "AI returned an image-based meal without any food or drink items");
    }

    return { meal, modelName: model };
  } catch (error) {
    outcome = error instanceof NoFoodInImageError || error instanceof NoFoodInTextError ? "no-food" : "failed";
    failureDetails = getMealGenerationFailureDetails(error);
    throw error;
  } finally {
    const usage = response?.usageMetadata;
    logger.info("AI meal model response", {
      model,
      outcome,
      ...failureDetails,
      latencyMillis: Date.now() - start,
      hasImage,
      finishReason: response?.candidates?.[0]?.finishReason,
      promptTokenCount: usage?.promptTokenCount,
      cachedContentTokenCount: usage?.cachedContentTokenCount,
      candidatesTokenCount: usage?.candidatesTokenCount,
      thoughtsTokenCount: usage?.thoughtsTokenCount,
      totalTokenCount: usage?.totalTokenCount,
    });
  }
}

/** Generate a text or photo meal with the configured model */
export async function generateMeal(
  input: MealGenerationInput,
  models: Pick<GoogleGenAI["models"], "generateContent"> = createMealAIClient().models,
  settings: AISettings = DEFAULT_AI_SETTINGS,
): Promise<GeneratedMealResult> {
  return generateWithAIRetry(
    getActiveAIModel(settings.isUsingLiteModel),
    (model) => generateMealWithModel(models, model, input, settings),
  );
}

/** Confirms the decoded bytes contain the WebP file signature */
export function isWebPImage(buffer: Buffer): boolean {
  return buffer.length >= 12 &&
    buffer.subarray(0, 4).toString("ascii") === "RIFF" &&
    buffer.subarray(8, 12).toString("ascii") === "WEBP";
}

/** Decodes and validates optional inline image data from the callable request */
export function parseInlineMealImage(data: Record<string, unknown>): InlineMealImage | null {
  const imageBase64 = data.imageBase64;
  const imageContentType = data.imageContentType;
  const imageBlurHash = data.imageBlurHash;

  if (imageBase64 === null || imageBase64 === undefined) {
    if (imageContentType !== null && imageContentType !== undefined) {
      throw new HttpsError("invalid-argument", getBackendErrorMessage("ERROR_AI_MEAL_IMAGE_DATA_REQUIRED"));
    }

    return null;
  }

  if (
    typeof imageBase64 !== "string" ||
    imageContentType !== MEAL_IMAGE_CONTENT_TYPE ||
    imageBase64.length > Math.ceil(MAX_INLINE_MEAL_IMAGE_BYTES / 3) * 4 + 4 ||
    (imageBlurHash !== null && imageBlurHash !== undefined &&
      (typeof imageBlurHash !== "string" || imageBlurHash.length > 100))
  ) {
    throw new HttpsError("invalid-argument", getBackendErrorMessage("ERROR_AI_MEAL_INVALID_IMAGE_DATA"));
  }

  const buffer = Buffer.from(imageBase64, "base64");

  if (
    buffer.length === 0 ||
    buffer.length > MAX_INLINE_MEAL_IMAGE_BYTES ||
    !isWebPImage(buffer)
  ) {
    throw new HttpsError("invalid-argument", getBackendErrorMessage("ERROR_AI_MEAL_INVALID_IMAGE_FILE"));
  }

  return {
    buffer,
    base64: imageBase64,
    contentType: MEAL_IMAGE_CONTENT_TYPE,
    blurHash: typeof imageBlurHash === "string" ? imageBlurHash : null,
  };
}

/** Recognizes app-generated meal IDs and keeps outcome document IDs out of the claims path */
export function isAIMealRequestId(value: unknown): value is string {
  return typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value);
}

/** Validates the authenticated callable payload */
export function parseAIMealCallableInput(value: unknown): AIMealCallableInput {
  const data = asRecord(value);

  if (data === null) {
    throw new HttpsError("invalid-argument", getBackendErrorMessage("ERROR_AI_MEAL_REQUEST_OBJECT_REQUIRED"));
  }

  const mealId = data.mealId;
  const languageCode = data.languageCode;

  if (
    !isAIMealRequestId(mealId) ||
    (languageCode !== "en" && languageCode !== "hr")
  ) {
    throw new HttpsError("invalid-argument", getBackendErrorMessage("ERROR_AI_MEAL_INVALID_REQUEST"));
  }

  return {
    mealId,
    languageCode,
    image: parseInlineMealImage(data),
  };
}

/** Returns the server-only claim document paired with one meal */
export function getAIMealGenerationClaimReference(
  mealReference: DocumentReference<DocumentData>,
): DocumentReference<DocumentData> {
  const userReference = mealReference.parent.parent;

  if (userReference === null) {
    throw new Error("Meal does not belong to a user document");
  }

  return userReference.collection(WEEKLY_AI_MEAL_TRIGGERS_COLLECTION).doc(mealReference.id);
}

/** Recognizes loading AI requests by their meal metadata */
export function isPendingAIMeal(data: DocumentData | undefined): data is DocumentData {
  return data?.isLoading === true && data.metadata?.methodOfCreation === "ai";
}

/** Start of the current Zagreb week */
export function getAIMealWeekStart(nowMillis: number): number {
  return DateTime.fromMillis(nowMillis, { zone: DEFAULT_TIMEZONE }).startOf("week").toMillis();
}

/** Retains the current week's timestamps and those still in the rolling minute */
export function retainAIMealAttempts(attempts: Timestamp[], nowMillis: number): Timestamp[] {
  const weekStart = getAIMealWeekStart(nowMillis);
  const minuteCutoff = nowMillis - AI_MEAL_ROLLING_WINDOW_MS;
  return attempts.filter((attempt) => attempt.toMillis() >= weekStart || attempt.toMillis() > minuteCutoff);
}

/** Returns the remaining weekly slots for free accounts */
export function getRemainingAIMealSlots(attempts: Timestamp[], nowMillis: number, weeklyLimit: number): number {
  const weekStart = getAIMealWeekStart(nowMillis);
  const usedSlots = attempts.filter((attempt) => attempt.toMillis() >= weekStart).length;
  return Math.max(0, weeklyLimit - usedSlots);
}

/** Checks completed successes or temporarily reserved slots against the weekly allowance */
export function isAIMealWeeklyLimitReached(attempts: Timestamp[], nowMillis: number, weeklyLimit: number): boolean {
  return getRemainingAIMealSlots(attempts, nowMillis, weeklyLimit) === 0;
}

/** Uses successes for the weekly allowance and all submitted attempts for rate limits */
export function getAIMealQuota(
  attempts: Timestamp[],
  nowMillis: number,
  otherAttempts: Timestamp[] = [],
  settings: AISettings = DEFAULT_AI_SETTINGS,
): {
  retainedAttempts: Timestamp[];
  freeRetryAtMillis: number | null;
  plusRetryAtMillis: number | null;
  weeklyLimitReached: boolean;
} {
  const localDay = DateTime.fromMillis(nowMillis, { zone: DEFAULT_TIMEZONE }).startOf("day");
  const dayStart = localDay.toMillis();
  const minuteCutoff = nowMillis - AI_MEAL_ROLLING_WINDOW_MS;
  const retainedAttempts = retainAIMealAttempts(attempts, nowMillis);
  const rateAttempts = [...retainedAttempts, ...otherAttempts];
  const dailyCount = rateAttempts.filter((attempt) => attempt.toMillis() >= dayStart).length;
  const recentAttemptMillis = rateAttempts
    .map((attempt) => attempt.toMillis())
    .filter((attempt) => attempt > minuteCutoff)
    .sort((first, second) => first - second);

  const minuteLimitAttempt = recentAttemptMillis.at(-settings.ai_meal_minute_limit);
  const minuteRetry = minuteLimitAttempt === undefined ?
    0 : minuteLimitAttempt + AI_MEAL_ROLLING_WINDOW_MS;

  /** Respect both the rolling minute and the tier's Zagreb calendar day */
  function retryAtMillis(dailyLimit: number): number | null {
    const dailyRetry = dailyCount >= dailyLimit ? localDay.plus({ days: 1 }).toMillis() : 0;
    return Math.max(dailyRetry, minuteRetry) || null;
  }

  return {
    retainedAttempts,
    freeRetryAtMillis: retryAtMillis(settings.ai_meal_free_daily_limit),
    plusRetryAtMillis: retryAtMillis(settings.ai_meal_plus_daily_limit),
    weeklyLimitReached: isAIMealWeeklyLimitReached(retainedAttempts, nowMillis, settings.ai_meal_free_weekly_limit),
  };
}

/** Reads the user's remaining free slots from completed successes */
export async function getRemainingFreeAIMeals(firestore: Firestore, userId: string, weeklyLimit: number): Promise<number> {
  const [successful, deletion] = await firestore.getAll(
    firestore.collection("users").doc(userId)
      .collection(WEEKLY_AI_MEAL_TRIGGERS_COLLECTION).doc(AI_MEAL_SUCCESSFUL_DOCUMENT_ID),
    firestore.collection(ACCOUNT_DELETION_JOBS).doc(userId),
  );
  if (!successful || !deletion || deletion.exists) {
    return 0;
  }
  return getRemainingAIMealSlots(successful.data()?.done ?? [], successful.readTime.toMillis(), weeklyLimit);
}

/** Checks the free allowance without consuming an attempt */
export async function hasFreeAIMealAttempt(firestore: Firestore, userId: string, weeklyLimit: number): Promise<boolean> {
  return (await getRemainingFreeAIMeals(firestore, userId, weeklyLimit)) > 0;
}

/** Claims one meal and reserves capacity until its outcome is known */
export async function claimPendingAIMeal(
  mealReference: DocumentReference<DocumentData>,
  leaseId: string,
  hasImage: boolean,
  subscriptionAccess: AIMealSubscriptionAccess,
  settings: AISettings,
): Promise<AIMealGenerationClaim> {
  const claimReference = getAIMealGenerationClaimReference(mealReference);
  const userReference = claimReference.parent.parent!;
  const successfulReference = claimReference.parent.doc(AI_MEAL_SUCCESSFUL_DOCUMENT_ID);
  const failedReference = claimReference.parent.doc(AI_MEAL_FAILED_DOCUMENT_ID);
  const invalidReference = claimReference.parent.doc(AI_MEAL_INVALID_DOCUMENT_ID);
  const pendingReference = claimReference.parent.doc(AI_MEAL_PENDING_DOCUMENT_ID);
  const deletionReference = mealReference.firestore.collection(ACCOUNT_DELETION_JOBS).doc(userReference.id);

  return mealReference.firestore.runTransaction<AIMealGenerationClaim>(async (transaction) => {
    if ((await transaction.get(deletionReference)).exists) {
      return { status: "not-ready" };
    }

    const mealSnapshot = await transaction.get(mealReference);
    const mealData = mealSnapshot.data();

    if (!isPendingAIMeal(mealData)) {
      return {
        status: "not-ready",
      };
    }

    const claimSnapshot = await transaction.get(claimReference);
    const existingExpiration = claimSnapshot.data()?.expiresAt;

    if (existingExpiration instanceof Timestamp && existingExpiration.toMillis() > claimSnapshot.readTime.toMillis()) {
      return {
        status: "busy",
      };
    }

    const text = typeof mealData.originalText === "string" ? mealData.originalText.trim() : "";
    if (text.length === 0 && !hasImage) {
      await finishExpiredAIMealClaim(transaction, claimSnapshot);
      rejectPendingAIMeal(transaction, mealReference, "MISSING_INPUT");
      return { status: "invalid-input" };
    }

    if (text.length > settings.ai_meal_max_description_length) {
      await finishExpiredAIMealClaim(transaction, claimSnapshot);
      rejectPendingAIMeal(transaction, mealReference, "DESCRIPTION_LIMIT");
      return { status: "invalid-input" };
    }

    // Check the persisted deadline before reserving capacity or verifying access
    const invalid = await transaction.get(invalidReference);
    const cooldownUntil = invalid.get("cooldownUntil");
    if (cooldownUntil instanceof Timestamp && cooldownUntil.toMillis() > invalid.readTime.toMillis()) {
      await finishExpiredAIMealClaim(transaction, claimSnapshot);
      rejectPendingAIMeal(transaction, mealReference, "INVALID_INPUT_COOLDOWN");
      return {
        status: "rate-limited",
        code: "INVALID_INPUT_COOLDOWN",
        retryAtMillis: cooldownUntil.toMillis(),
      };
    }

    const [successful, failed, pending] = await Promise.all([
      transaction.get(successfulReference),
      transaction.get(failedReference),
      transaction.get(pendingReference),
    ]);
    const claimedAt = pending.readTime;
    const nowMillis = claimedAt.toMillis();
    const reservations: AIMealReservation[] = pending.data()?.reservations ?? [];
    const pendingCutoff = Math.min(getAIMealWeekStart(nowMillis), nowMillis - AI_MEAL_ROLLING_WINDOW_MS);
    const recentPending = reservations.filter((entry) => entry.claimedAt.toMillis() >= pendingCutoff);
    const pendingAttempts = recentPending.map((entry) => entry.claimedAt);
    const failedDone: Timestamp[] = failed.data()?.done ?? [];
    const quota = getAIMealQuota(successful.data()?.done ?? [], nowMillis, [
      ...failedDone,
      ...pendingAttempts,
    ], settings);

    // Verify access only when the tier changes the result or the retry time
    const dailyLimitDiffers = quota.freeRetryAtMillis !== quota.plusRetryAtMillis;
    if (quota.weeklyLimitReached || dailyLimitDiffers) {
      if (subscriptionAccess === "unchecked") {
        return { status: "subscription-required" };
      }
      if (subscriptionAccess === "unavailable") {
        await finishExpiredAIMealClaim(transaction, claimSnapshot);
        transaction.delete(mealReference);
        return { status: "subscription-unavailable" };
      }
    }

    if (quota.weeklyLimitReached && subscriptionAccess === "free") {
      await finishExpiredAIMealClaim(transaction, claimSnapshot);
      transaction.delete(mealReference);
      return { status: "subscription-required" };
    }

    const retryAtMillis = subscriptionAccess === "subscribed" ? quota.plusRetryAtMillis : quota.freeRetryAtMillis;
    const activeReservations = recentPending.filter((entry) =>
      entry.claimedAt.toMillis() + AI_MEAL_GENERATION_LEASE_DURATION_MS > nowMillis);
    const weeklySlotsReserved = subscriptionAccess !== "subscribed" && isAIMealWeeklyLimitReached([
      ...quota.retainedAttempts,
      ...activeReservations.map((entry) => entry.claimedAt),
    ], nowMillis, settings.ai_meal_free_weekly_limit);
    if (retryAtMillis === null && weeklySlotsReserved && subscriptionAccess === "unchecked") {
      // Subscribers can proceed while free slots are reserved by requests still running
      return { status: "subscription-required" };
    }

    if (retryAtMillis !== null || weeklySlotsReserved) {
      await finishExpiredAIMealClaim(transaction, claimSnapshot);
      rejectPendingAIMeal(transaction, mealReference, "RATE_LIMIT");

      return {
        status: "rate-limited",
        code: "RATE_LIMIT",
        retryAtMillis: retryAtMillis ?? nowMillis + AI_MEAL_ROLLING_WINDOW_MS,
      };
    }

    // Keep counting a previous attempt if Firestore TTL already removed its expired claim
    const previousClaimedAt = claimSnapshot.data()?.claimedAt ??
      recentPending.find((entry) => entry.mealId === mealReference.id)?.claimedAt;
    if (previousClaimedAt instanceof Timestamp) {
      transaction.set(failedReference, {
        done: retainAIMealAttempts([...failedDone, previousClaimedAt], nowMillis),
      });
    }
    // A shared write makes concurrent claims reserve capacity against the same snapshot
    transaction.set(pendingReference, {
      reservations: [...recentPending.filter((entry) => entry.mealId !== mealReference.id), { mealId: mealReference.id, claimedAt }],
    });

    transaction.set(claimReference, {
      leaseId,
      mealCreatedAt: mealSnapshot.createTime,
      descriptionHash: createHash("sha256").update(text).digest("hex"),
      claimedAt,
      expiresAt: Timestamp.fromMillis(
        nowMillis + AI_MEAL_GENERATION_LEASE_DURATION_MS,
      ),
    });

    return {
      status: "claimed",
      text: text || null,
    };
  });
}

/** Marks a rejected request without treating it as a new generation attempt */
export function rejectPendingAIMeal(
  transaction: Transaction,
  mealReference: DocumentReference<DocumentData>,
  code: AIMealErrorCode,
): void {
  transaction.update(mealReference, {
    isLoading: false,
    errors: [{ code }],
    metadata: { methodOfCreation: "ai" },
  });
}

/** Count recent submissions and keep the original deadline for overlapping generations */
export function getInvalidAIMealState(
  history: Timestamp[],
  claimedAt: Timestamp,
  cooldownUntil: Timestamp | null,
  nowMillis: number,
  settings: AISettings = DEFAULT_AI_SETTINGS,
): { done: Timestamp[]; cooldownUntil: Timestamp | null } {
  const cutoff = nowMillis - settings.ai_meal_invalid_window_minutes * 60_000;
  const done = [...history, claimedAt].filter((attempt) => attempt.toMillis() > cutoff);
  if (cooldownUntil && cooldownUntil.toMillis() > nowMillis) {
    return { done, cooldownUntil };
  }
  return {
    done,
    cooldownUntil: done.length > settings.ai_meal_invalid_limit ?
      Timestamp.fromMillis(nowMillis + settings.ai_meal_invalid_cooldown_minutes * 60_000) : null,
  };
}

/** Moves a claimed attempt to its outcome and releases the reservation in the same transaction */
export async function recordAIMealOutcome(
  transaction: Transaction,
  claimReference: DocumentReference<DocumentData>,
  claimedAt: Timestamp,
  outcome: "successful" | "failed" | "invalid",
  settings: AISettings = DEFAULT_AI_SETTINGS,
): Promise<Timestamp | null> {
  // Invalid submissions remain failed attempts for the minute and daily limits
  const outcomeReference = claimReference.parent.doc(outcome === "invalid" ? AI_MEAL_FAILED_DOCUMENT_ID : outcome);
  const invalidReference = claimReference.parent.doc(AI_MEAL_INVALID_DOCUMENT_ID);
  const pendingReference = claimReference.parent.doc(AI_MEAL_PENDING_DOCUMENT_ID);
  const [completed, pending, invalid] = await Promise.all([
    transaction.get(outcomeReference),
    transaction.get(pendingReference),
    outcome === "invalid" ? transaction.get(invalidReference) : undefined,
  ]);
  const reservations: AIMealReservation[] = pending.data()?.reservations ?? [];

  let cooldownUntil: Timestamp | null = null;
  if (invalid) {
    const state = getInvalidAIMealState(
      invalid.get("done") ?? [],
      claimedAt,
      invalid.get("cooldownUntil") ?? null,
      invalid.readTime.toMillis(),
      settings,
    );
    transaction.set(invalidReference, state);
    cooldownUntil = state.cooldownUntil;
  }

  transaction.set(outcomeReference, {
    done: retainAIMealAttempts([...(completed.data()?.done ?? []), claimedAt], completed.readTime.toMillis()),
  });
  transaction.set(pendingReference, {
    reservations: reservations.filter((entry) => entry.mealId !== claimReference.id),
  });
  transaction.delete(claimReference);
  return cooldownUntil;
}

/** Records a previously started request that expired before a retry */
export async function finishExpiredAIMealClaim(
  transaction: Transaction,
  claim: DocumentSnapshot<DocumentData>,
): Promise<void> {
  const claimedAt = claim.data()?.claimedAt;
  if (claimedAt instanceof Timestamp) {
    await recordAIMealOutcome(transaction, claim.ref, claimedAt, "failed");
  } else if (claim.exists) {
    transaction.delete(claim.ref);
  }
}

/** Persists the terminal meal and records the outcome while the caller owns its lease */
export async function finalizePendingAIMeal(
  mealReference: DocumentReference<DocumentData>,
  leaseId: string,
  updates: DocumentData,
  outcome: "successful" | "failed",
  settings: AISettings = DEFAULT_AI_SETTINGS,
): Promise<{ finalized: boolean; cooldownUntil: Timestamp | null }> {
  const claimReference = getAIMealGenerationClaimReference(mealReference);
  const deletionReference = mealReference.firestore.collection(ACCOUNT_DELETION_JOBS).doc(claimReference.parent.parent!.id);

  return mealReference.firestore.runTransaction(async (transaction) => {
    const [claimSnapshot, deletion] = await Promise.all([
      transaction.get(claimReference),
      transaction.get(deletionReference),
    ]);
    const claim = claimSnapshot.data();
    if (deletion.exists || claim?.leaseId !== leaseId || !(claim.claimedAt instanceof Timestamp) ||
      !(claim.expiresAt instanceof Timestamp) || claim.expiresAt.toMillis() <= claimSnapshot.readTime.toMillis()) {
      return { finalized: false, cooldownUntil: null };
    }

    const mealSnapshot = await transaction.get(mealReference);
    const mealData = mealSnapshot.data();

    // A replacement meal or revised description needs a fresh generation
    const text = typeof mealData?.originalText === "string" ? mealData.originalText.trim() : "";
    const isPending = isPendingAIMeal(mealData) &&
      mealSnapshot.createTime?.isEqual(claim.mealCreatedAt) === true &&
      createHash("sha256").update(text).digest("hex") === claim.descriptionHash;
    // Use the server result even if the user removed the meal during generation
    const code = updates.errors?.[0]?.code;
    const invalid = outcome === "failed" && (code === "NO_FOOD_IN_IMAGE" || code === "NO_FOOD_IN_TEXT");
    const result = isPending ? outcome : "failed";
    const cooldownUntil = await recordAIMealOutcome(transaction, claimReference, claim.claimedAt, invalid ? "invalid" : result, settings);
    if (isPending) {
      transaction.update(mealReference, updates);
    }

    return { finalized: isPending, cooldownUntil };
  });
}

/** Uploads the image buffer without blocking Gemini generation */
export async function uploadAIMealImage(
  userId: string,
  mealId: string,
  image: InlineMealImage,
): Promise<UploadedMealImage> {
  // Isolate each upload so a failed attempt cannot remove an earlier meal image
  const storagePath = `users/${userId}/meal-images/${randomUUID()}.webp`;
  const file = getStorage().bucket(APP_STORAGE_BUCKET).file(storagePath);

  await file.save(image.buffer, {
    resumable: false,
    metadata: {
      contentType: image.contentType,
      metadata: {
        // The app resolves this image through Firebase Storage getDownloadURL
        firebaseStorageDownloadTokens: randomUUID(),
        mealId,
        userId,
      },
    },
  });

  return {
    storagePath,
    blurHash: image.blurHash,
  };
}

/** Extracts safe diagnostic fields from Storage failures */
export function getMealImageStorageFailureDetails(error: unknown) {
  const code = error instanceof Error && "code" in error ? error.code : undefined;
  return {
    errorType: error instanceof Error ? error.name : "unknown",
    errorCode: typeof code === "string" || typeof code === "number" ? code : undefined,
  };
}

/** Deletes an uploaded image when generation cannot use it */
export async function deleteAIMealImage(storagePath: string): Promise<void> {
  try {
    await getStorage()
      .bucket(APP_STORAGE_BUCKET)
      .file(storagePath)
      .delete({ ignoreNotFound: true });
  } catch (error) {
    // Cleanup must not prevent the meal from reaching its terminal state
    logger.write({
      severity: "ERROR",
      message: "Deleting unused AI meal image failed",
      storagePath,
      ...getMealImageStorageFailureDetails(error),
    });
  }
}

/** Report the same server-calculated wait on activation and subsequent blocked requests */
export function invalidInputCooldownError(retryAtMillis: number, languageCode: "en" | "hr"): HttpsError {
  const language = languageCode === "hr" ? "HR" : "EN";
  return new HttpsError("resource-exhausted", getBackendErrorMessage(`ERROR_AI_MEAL_RATE_LIMIT_${language}`), {
    reason: "rate-limited",
    code: "INVALID_INPUT_COOLDOWN",
    retryAtMillis,
    remainingMinutes: Math.max(1, Math.ceil((retryAtMillis - Date.now()) / 60_000)),
  });
}

/** Generates, uploads, and persists one callable AI meal request */
export async function processCallableAIMeal(
  userId: string,
  value: unknown,
  verifySubscriptionAccess: () => Promise<Exclude<AIMealSubscriptionAccess, "unchecked">>,
): Promise<AIMealCallableResult> {
  const backendStartedAt = performance.now();
  const input = parseAIMealCallableInput(value);
  const settings = await getMealSettings();
  const mealReference = getFirestore()
    .collection("users")
    .doc(userId)
    .collection("meals")
    .doc(input.mealId);
  const leaseId = randomUUID();
  let claim = await claimPendingAIMeal(
    mealReference,
    leaseId,
    input.image !== null,
    "unchecked",
    settings,
  );

  if (claim.status === "subscription-required") {
    const subscriptionAccess = await verifySubscriptionAccess();
    claim = await claimPendingAIMeal(
      mealReference,
      leaseId,
      input.image !== null,
      subscriptionAccess,
      settings,
    );
  }

  if (claim.status === "busy") {
    return { success: true, pending: true };
  }

  if (claim.status === "not-ready") {
    throw new HttpsError("failed-precondition", getBackendErrorMessage("ERROR_AI_MEAL_NOT_READY"));
  }

  if (claim.status === "subscription-required") {
    throw new HttpsError("permission-denied", getBackendErrorMessage("ERROR_AI_MEAL_WEEKLY_LIMIT"), {
      reason: claim.status,
    });
  }

  if (claim.status === "subscription-unavailable") {
    throw new HttpsError("unavailable", getBackendErrorMessage("ERROR_SUBSCRIPTION_UNAVAILABLE"), {
      reason: claim.status,
    });
  }

  if (claim.status === "rate-limited") {
    if (claim.code === "INVALID_INPUT_COOLDOWN") {
      throw invalidInputCooldownError(claim.retryAtMillis, input.languageCode);
    }
    const language = input.languageCode === "hr" ? "HR" : "EN";
    const message = getBackendErrorMessage(`ERROR_AI_MEAL_RATE_LIMIT_${language}`);
    throw new HttpsError("resource-exhausted", message, {
      code: claim.code,
      retryAtMillis: claim.retryAtMillis,
      reason: claim.status,
    });
  }

  if (claim.status === "invalid-input") {
    return { success: false, failureReason: "validation" };
  }

  const generationStartedAt = performance.now();
  let durationMilliseconds = 0;
  const generationPromise = generateMeal({
    text: claim.text,
    imageBase64: input.image?.base64 ?? null,
    imageContentType: input.image?.contentType ?? null,
  }, undefined, settings).finally(() => {
    durationMilliseconds = Math.round(performance.now() - generationStartedAt);
  });
  const imageUploadPromise = input.image === null ?
    Promise.resolve<UploadedMealImage | null>(null) :
    uploadAIMealImage(userId, input.mealId, input.image);
  const [generationOutcome, imageUploadOutcome] = await Promise.allSettled([
    generationPromise,
    imageUploadPromise,
  ]);

  if (generationOutcome.status === "rejected") {
    if (
      imageUploadOutcome.status === "fulfilled" &&
      imageUploadOutcome.value !== null
    ) {
      await deleteAIMealImage(imageUploadOutcome.value.storagePath);
    }

    const failure = generationOutcome.reason;
    let code: AIMealErrorCode;
    if (failure instanceof NoFoodInImageError) {
      code = "NO_FOOD_IN_IMAGE";
    } else if (failure instanceof NoFoodInTextError) {
      code = "NO_FOOD_IN_TEXT";
    } else {
      code = "GENERATION";
      logger.write({
        severity: "ERROR",
        message: "AI meal generation failed",
        userId,
        mealId: input.mealId,
        ...getMealGenerationFailureDetails(failure),
      });
    }

    const { finalized, cooldownUntil } = await finalizePendingAIMeal(mealReference, leaseId, {
      isLoading: false,
      errors: [{ code }],
      metadata: { methodOfCreation: "ai", durationMilliseconds },
    }, "failed", settings);
    if (finalized && cooldownUntil) {
      throw invalidInputCooldownError(cooldownUntil.toMillis(), input.languageCode);
    }

    return { success: false };
  }

  const imageUploadFailed = imageUploadOutcome.status === "rejected";
  const uploadedImage = imageUploadOutcome.status === "fulfilled" ?
    imageUploadOutcome.value :
    null;

  if (imageUploadFailed) {
    logger.write({
      severity: "ERROR",
      message: "Uploading callable AI meal image failed",
      userId,
      mealId: input.mealId,
      ...getMealImageStorageFailureDetails(imageUploadOutcome.reason),
    });
  }

  const { finalized } = await finalizePendingAIMeal(mealReference, leaseId, {
    ...generationOutcome.value.meal,
    imageStoragePath: uploadedImage?.storagePath ?? null,
    imageBlurHash: uploadedImage?.blurHash ?? null,
    metadata: {
      methodOfCreation: "ai",
      durationMilliseconds,
      model: generationOutcome.value.modelName,
    },
    isLoading: false,
    errors: imageUploadFailed ? [{ code: "IMAGE_UPLOAD" satisfies AIMealErrorCode }] : null,
  }, imageUploadFailed ? "failed" : "successful", settings);

  if (!finalized && uploadedImage !== null) {
    await deleteAIMealImage(uploadedImage.storagePath);
  }

  if (!finalized) {
    return { success: false, failureReason: "persistence" };
  }

  if (imageUploadFailed) {
    return { success: false, failureReason: "image_upload" };
  }

  return {
    success: true,
    metrics: {
      model: generationOutcome.value.modelName,
      durationMs: durationMilliseconds,
      backendDurationMs: Math.round(performance.now() - backendStartedAt),
      foodCount: generationOutcome.value.meal.foods.length,
    },
  };
}
