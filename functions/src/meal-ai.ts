/**
 * Generates compact localized meals from text and inline images with Gemini
 */

import {
  ApiError,
  type GenerateContentResponse,
  GoogleGenAI,
  MediaResolution,
  type Part,
  ThinkingLevel,
} from "@google/genai";
import { randomUUID } from "node:crypto";
import { performance } from "node:perf_hooks";
import { getApp } from "firebase-admin/app";
import {
  type DocumentData,
  type DocumentReference,
  type DocumentSnapshot,
  FieldValue,
  type Firestore,
  getFirestore,
  Timestamp,
  type Transaction,
} from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import * as logger from "firebase-functions/logger";
import { HttpsError } from "firebase-functions/v2/https";

import { ACCOUNT_DELETION_JOBS } from "./account-deletion.ts";
import { getAIIntegerSetting } from "./ai-config.ts";

/** Localized text generated once for each supported app language */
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
  "highProtein",
  "sugary",
  "highSodium",
  "highSaturatedFat",
  "lowFiber",
  "mixed",
  "alcoholicDrink",
  "unsweetenedDrink",
  "highFiber",
  "sweetenedDrink",
  "fruitJuice",
  "caffeinatedDrink",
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

/** Result of a successful model attempt */
export interface GeneratedMealResult {
  meal: GeneratedMeal;
  modelName: typeof MEAL_AI_PRIMARY_MODEL | typeof MEAL_AI_TEXT_FALLBACK_MODEL;
  attempt: 1 | 2;
}

/** Signals that the supplied photo has no recognizable food or drink */
export class NoFoodInImageError extends Error { }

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
  | { status: "rate-limited"; retryAtMillis: number; message: string };

/** Subscription access is checked only when a request reaches the weekly limit */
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
      attempt: GeneratedMealResult["attempt"];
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

/** Primary model for all meals and the alternate model for text-only requests */
export const MEAL_AI_PRIMARY_MODEL = "gemini-3.5-flash-lite";
export const MEAL_AI_TEXT_FALLBACK_MODEL = "gemini-3.1-flash-lite";

/** Bounds input length and leaves room for a complete bilingual response */
export const MAX_AI_MEAL_DESCRIPTION_LENGTH = 2000;
export const AI_MEAL_MAX_OUTPUT_TOKENS = 4096;

/** Returns the backend description limit shared by request validation and prompt assembly */
export function getAIMealDescriptionLimit(): number {
  return getAIIntegerSetting("AI_MEAL_MAX_DESCRIPTION_LENGTH", MAX_AI_MEAL_DESCRIPTION_LENGTH);
}

/** Transient HTTP statuses eligible for the single delayed fallback */
export const MEAL_AI_RETRYABLE_STATUSES = [408, 429, 500, 502, 503, 504];

/** Inline images are already compressed to WebP by the Flutter app */
export const MEAL_IMAGE_CONTENT_TYPE = "image/webp";

/** Raw image limit leaves room below callable limits after Base64 encoding */
export const MAX_INLINE_MEAL_IMAGE_BYTES = 5 * 1024 * 1024;

/** Lease outlives the function timeout while allowing crashed jobs to recover */
export const AI_MEAL_GENERATION_LEASE_DURATION_MS = 10 * 60 * 1000;

/** Per-user AI meal generation limits */
export const AI_MEAL_MINUTE_LIMIT = 3;
export const AI_MEAL_DAILY_LIMIT = 25;
export const AI_MEAL_FREE_WEEKLY_LIMIT = 3;
export const AI_MEAL_ROLLING_WINDOW_MS = 60 * 1000;
export const UTC_DAY_MILLIS = 24 * 60 * 60 * 1000;

/** Server-only collection containing claims, pending reservations, and completed outcomes */
export const WEEKLY_AI_MEAL_TRIGGERS_COLLECTION = "weeklyAIMealTriggers";
export const AI_MEAL_PENDING_DOCUMENT_ID = "pending";
export const AI_MEAL_SUCCESSFUL_DOCUMENT_ID = "successful";
export const AI_MEAL_FAILED_DOCUMENT_ID = "failed";

/** Holds a free slot while a request is running without consuming the allowance */
export type AIMealReservation = { mealId: string; claimedAt: Timestamp };

/** Maximum time before an interrupted callable request is marked failed */
export const AI_MEAL_REQUEST_TIMEOUT_MS = 15 * 60 * 1000;

/** Maximum abandoned requests processed by one cleanup occurrence */
export const AI_MEAL_CLEANUP_LIMIT = 200;

/** Instructions preserve extraction while preventing duplicated shared values */
export const MEAL_SYSTEM_INSTRUCTION = `
You will receive text and / or an image describing what the user ate.

When an image is supplied, check that it shows at least one recognizable food, drink, or edible ingredient.

If the image is unrelated or too unclear to identify any such item, return only {"status":"no_food_in_image"}, even if the accompanying text describes food.

For a meal, return status {"status":"meal"}, put the extracted foods and estimated nutrition in the meal object.
Include each identified drink as a food item, even if it has zero calories.

If quantity is unclear, make a reasonable estimate.
If nutrition is unknown, estimate based on typical values.

The user's text may be written in any language.
Understand it in its original language.

Return English and Croatian for the localized name, unit, and mealSummary objects.

Write 2-3 short sentences per language in mealSummary, with the same assessment in both languages and a maximum of 500 characters each.

Regarding mealType, choose one category based on the most distinctive supported trait of the whole entry, or return null if there is too little information to classify it confidently:
- balanced: a varied meal with a good mix of protein, fiber-rich foods, and other nutrients
- highProtein: protein is the standout feature, including protein shakes
- highFiber: the portions of fiber-rich foods make fiber the standout feature
- sugary: sugar is the standout feature of an entry that includes food, such as when sweets dominate
- highSodium: sodium is the standout concern based on the ingredients and portions
- highSaturatedFat: saturated fat is the standout concern based on the ingredients and portions
- lowFiber: the meal has few sources of fiber and that is its standout nutritional trait
- mixed: enough information to assess the entry, but no single category stands out
- alcoholicDrink: an entry consisting only of alcoholic beverages, including sweet cocktails
- unsweetenedDrink: an entry consisting only of unsweetened beverages, such as water or herbal tea
- sweetenedDrink: a drink-only entry where sweetening is the defining feature, such as soda, sweet tea, or a latte with flavored syrup
- fruitJuice: a drink-only entry dominated by 100% fruit juice, such as orange or apple juice
- caffeinatedDrink: a drink-only entry where caffeine is a defining feature, such as espresso or an energy drink

Use drink-only categories only when the entry consists of drinks. Prefer alcoholicDrink for alcoholic cocktails and highProtein for protein shakes when they fit more than one category. Prefer fruitJuice for 100% fruit juice and caffeinatedDrink for espresso and energy drinks, including sweetened energy drinks. For other coffee and tea drinks, use sweetenedDrink when sweetening stands out, caffeinatedDrink when caffeine stands out, or unsweetenedDrink for plain drinks with no standout caffeine trait. Do not infer high saturated fat from total fat alone.

Evaluate the meal as a whole based on its foods, portions, and estimated nutrition. Describe relevant nutritional strengths or trade-offs, such as protein, fiber, or the balance of carbohydrates and fats.

Treat uncertain values as estimates and avoid unsupported health claims.

All quantities, nutrition values, emojis, and colors must appear only once as shared values.

Keep JSON property names unchanged and preserve standard unit symbols such as g and ml.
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
      description: "Equivalent nutritional assessments in English and Croatian, each using 2-3 short sentences and at most 500 characters",
    },
  },
};

/** Lets Gemini report an unrelated image without supplying meal data */
export const MEAL_GENERATION_RESPONSE_SCHEMA: Record<string, unknown> = {
  type: "object",
  propertyOrdering: ["status", "meal"],
  required: ["status"],
  additionalProperties: false,
  properties: {
    status: { type: "string", enum: ["meal", "no_food_in_image"] },
    meal: MEAL_RESPONSE_SCHEMA,
  },
};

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
export function parseGeneratedMeal(text: string | undefined): GeneratedMeal {
  if (text === undefined) {
    throw new MealResponseError("missing_response", "AI returned no meal data");
  }

  const response = asRecord(JSON.parse(text));
  if (response?.status === "no_food_in_image") {
    throw new NoFoodInImageError("Meal photo contains no recognizable food or drink");
  }

  const meal = response?.status === "meal" ? asRecord(response.meal) : null;

  if (
    meal === null ||
    !Array.isArray(meal.foods) ||
    meal.foods.length > 200
  ) {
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
export function buildMealContentParts(input: MealGenerationInput): Part[] {
  const parts: Part[] = [];

  if (input.text !== null && input.text.length > 0) {
    if (input.text.length > getAIMealDescriptionLimit()) {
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
  model: typeof MEAL_AI_PRIMARY_MODEL | typeof MEAL_AI_TEXT_FALLBACK_MODEL,
  input: MealGenerationInput,
  attempt: 1 | 2 = 1,
): Promise<GeneratedMealResult> {
  const parts = buildMealContentParts(input);
  const maxOutputTokens = getAIIntegerSetting("AI_MEAL_MAX_OUTPUT_TOKENS", AI_MEAL_MAX_OUTPUT_TOKENS);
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
        responseJsonSchema: MEAL_GENERATION_RESPONSE_SCHEMA,
        mediaResolution: MediaResolution.MEDIA_RESOLUTION_MEDIUM,
        thinkingConfig: { thinkingLevel: ThinkingLevel.MINIMAL },
        maxOutputTokens,
      },
    });

    const meal = parseGeneratedMeal(response.text);
    if (input.imageBase64 !== null && meal.foods.length === 0) {
      throw new MealResponseError("missing_foods", "AI returned an image-based meal without any food or drink items");
    }

    return { meal, modelName: model, attempt };
  } catch (error) {
    outcome = error instanceof NoFoodInImageError ? "no-food" : "failed";
    failureDetails = getMealGenerationFailureDetails(error);
    throw error;
  } finally {
    const usage = response?.usageMetadata;
    logger.info("AI meal model attempt", {
      model,
      attempt,
      outcome,
      ...failureDetails,
      latencyMillis: Date.now() - start,
      hasImage: input.imageBase64 !== null,
      finishReason: response?.candidates?.[0]?.finishReason,
      promptTokenCount: usage?.promptTokenCount,
      cachedContentTokenCount: usage?.cachedContentTokenCount,
      candidatesTokenCount: usage?.candidatesTokenCount,
      thoughtsTokenCount: usage?.thoughtsTokenCount,
      totalTokenCount: usage?.totalTokenCount,
    });
  }
}

/** Retries once with the fallback model after a transient provider failure */
export async function generateMeal(
  input: MealGenerationInput,
  models: Pick<GoogleGenAI["models"], "generateContent"> = createMealAIClient().models,
): Promise<GeneratedMealResult> {
  try {
    return await generateMealWithModel(models, MEAL_AI_PRIMARY_MODEL, input);
  } catch (error) {
    if (!(error instanceof ApiError) || !MEAL_AI_RETRYABLE_STATUSES.includes(error.status)) {
      throw error;
    }
  }

  // The alternate model can mistake a caption for food in an unrelated photo
  const fallbackModel = input.imageBase64 === null ? MEAL_AI_TEXT_FALLBACK_MODEL : MEAL_AI_PRIMARY_MODEL;
  await new Promise((resolve) => setTimeout(resolve, 1000 + Math.random() * 500));
  return generateMealWithModel(models, fallbackModel, input, 2);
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
      throw new HttpsError("invalid-argument", "Image content type requires image data");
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
    throw new HttpsError("invalid-argument", "Invalid meal image data");
  }

  const buffer = Buffer.from(imageBase64, "base64");

  if (
    buffer.length === 0 ||
    buffer.length > MAX_INLINE_MEAL_IMAGE_BYTES ||
    !isWebPImage(buffer)
  ) {
    throw new HttpsError("invalid-argument", "Invalid meal image file");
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
    throw new HttpsError("invalid-argument", "Meal request must be an object");
  }

  const mealId = data.mealId;
  const languageCode = data.languageCode;

  if (
    !isAIMealRequestId(mealId) ||
    (languageCode !== "en" && languageCode !== "hr")
  ) {
    throw new HttpsError("invalid-argument", "Invalid meal request");
  }

  return {
    mealId,
    languageCode,
    image: parseInlineMealImage(data),
  };
}

/** Returns a short localized meal error suitable for direct display */
export function getMealGenerationError(languageCode: string): string {
  return languageCode === "en" ?
    "Meal generation failed, try again" :
    "Generiranje obroka nije uspjelo, pokušaj ponovno";
}

/** Returns a localized message when the photo contains no recognizable food or drink */
export function getNoFoodInImageError(languageCode: string): string {
  return languageCode === "en" ?
    "No food or drink was recognized in this photo" :
    "Na fotografiji nije prepoznata hrana ni piće";
}

/** Returns a short localized image upload error suitable for direct display */
export function getMealImageUploadError(languageCode: string): string {
  return languageCode === "en" ?
    "Image upload failed" :
    "Prijenos slike nije uspio";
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

/** Enables the weekly allowance unless explicitly disabled in the Functions environment */
export function isAIMealFreeWeeklyLimitEnabled(): boolean {
  const enabled = process.env.AI_MEAL_FREE_WEEKLY_LIMIT_ENABLED ?? "true";
  if (enabled !== "true" && enabled !== "false") {
    throw new Error("AI_MEAL_FREE_WEEKLY_LIMIT_ENABLED must be true or false");
  }
  return enabled === "true";
}

/** Returns the configured weekly limit, or null when it is disabled */
export function getAIMealWeeklyLimit(): number | null {
  return isAIMealFreeWeeklyLimitEnabled() ?
    getAIIntegerSetting("AI_MEAL_FREE_WEEKLY_LIMIT", AI_MEAL_FREE_WEEKLY_LIMIT) : null;
}

/** Publishes the same limit used by server-side enforcement for the allowance listener */
export async function publishAIMealAllowanceSettings(firestore: Firestore): Promise<void> {
  const settings = firestore.collection("appSettings").doc("aiMealAllowance");
  const weeklyLimit = getAIMealWeeklyLimit();
  const snapshot = await settings.get();
  if (snapshot.data()?.weeklyLimit !== weeklyLimit) {
    await settings.set({weeklyLimit});
  }
}

/** Finds the Monday at midnight UTC for an attempt */
export function getAIMealWeekStart(nowMillis: number): number {
  const dayStart = nowMillis - nowMillis % UTC_DAY_MILLIS;
  const daysSinceMonday = (new Date(dayStart).getUTCDay() + 6) % 7;
  return dayStart - daysSinceMonday * UTC_DAY_MILLIS;
}

/** Retains the current week's timestamps and those still in the rolling minute */
export function retainAIMealAttempts(attempts: Timestamp[], nowMillis: number): Timestamp[] {
  const weekStart = getAIMealWeekStart(nowMillis);
  const minuteCutoff = nowMillis - AI_MEAL_ROLLING_WINDOW_MS;
  return attempts.filter((attempt) => attempt.toMillis() >= weekStart || attempt.toMillis() > minuteCutoff);
}

/** Returns the remaining weekly slots, or null when the allowance is disabled */
export function getRemainingAIMealSlots(attempts: Timestamp[], nowMillis: number): number | null {
  const weeklyLimit = getAIMealWeeklyLimit();
  if (weeklyLimit === null) {
    return null;
  }
  const weekStart = getAIMealWeekStart(nowMillis);
  const usedSlots = attempts.filter((attempt) => attempt.toMillis() >= weekStart).length;
  return Math.max(0, weeklyLimit - usedSlots);
}

/** Checks completed successes or temporarily reserved slots against the weekly allowance */
export function isAIMealWeeklyLimitReached(attempts: Timestamp[], nowMillis: number): boolean {
  return getRemainingAIMealSlots(attempts, nowMillis) === 0;
}

/** Uses successes for the weekly allowance and all submitted attempts for rate limits */
export function getAIMealQuota(attempts: Timestamp[], nowMillis: number, otherAttempts: Timestamp[] = []): {
  retainedAttempts: Timestamp[];
  retryAtMillis: number | null;
  weeklyLimitReached: boolean;
} {
  const dayStart = nowMillis - nowMillis % UTC_DAY_MILLIS;
  const minuteCutoff = nowMillis - AI_MEAL_ROLLING_WINDOW_MS;
  const retainedAttempts = retainAIMealAttempts(attempts, nowMillis);
  const rateAttempts = [...retainedAttempts, ...otherAttempts];
  const dailyCount = rateAttempts.filter((attempt) => attempt.toMillis() >= dayStart).length;
  const recentAttemptMillis = rateAttempts
    .map((attempt) => attempt.toMillis())
    .filter((attempt) => attempt > minuteCutoff)
    .sort((first, second) => first - second);

  const dailyLimit = getAIIntegerSetting("AI_MEAL_DAILY_LIMIT", AI_MEAL_DAILY_LIMIT);
  const minuteLimit = getAIIntegerSetting("AI_MEAL_MINUTE_LIMIT", AI_MEAL_MINUTE_LIMIT);
  const dailyRetry = dailyCount >= dailyLimit ? dayStart + UTC_DAY_MILLIS : 0;
  const minuteLimitAttempt = recentAttemptMillis.at(-minuteLimit);
  const minuteRetry = minuteLimitAttempt === undefined ?
    0 : minuteLimitAttempt + AI_MEAL_ROLLING_WINDOW_MS;
  return {
    retainedAttempts,
    retryAtMillis: Math.max(dailyRetry, minuteRetry) || null,
    weeklyLimitReached: isAIMealWeeklyLimitReached(retainedAttempts, nowMillis),
  };
}

/** Reads the user's remaining free slots from completed successes */
export async function getRemainingFreeAIMeals(firestore: Firestore, userId: string): Promise<number | null> {
  if (!isAIMealFreeWeeklyLimitEnabled()) {
    return null;
  }

  const successful = await firestore.collection("users").doc(userId)
    .collection(WEEKLY_AI_MEAL_TRIGGERS_COLLECTION).doc(AI_MEAL_SUCCESSFUL_DOCUMENT_ID).get();
  return getRemainingAIMealSlots(successful.data()?.done ?? [], successful.readTime.toMillis());
}

/** Checks the free allowance without consuming an attempt */
export async function hasFreeAIMealAttempt(firestore: Firestore, userId: string): Promise<boolean> {
  return (await getRemainingFreeAIMeals(firestore, userId)) !== 0;
}

/** Claims one meal and reserves capacity until its outcome is known */
export async function claimPendingAIMeal(
  mealReference: DocumentReference<DocumentData>,
  leaseId: string,
  languageCode: AIMealCallableInput["languageCode"],
  hasImage: boolean,
  subscriptionAccess: AIMealSubscriptionAccess,
): Promise<AIMealGenerationClaim> {
  const claimReference = getAIMealGenerationClaimReference(mealReference);
  const userReference = claimReference.parent.parent!;
  const successfulReference = claimReference.parent.doc(AI_MEAL_SUCCESSFUL_DOCUMENT_ID);
  const failedReference = claimReference.parent.doc(AI_MEAL_FAILED_DOCUMENT_ID);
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
    const descriptionLimit = getAIMealDescriptionLimit();
    if (text.length > descriptionLimit) {
      const message = languageCode === "en" ?
        `Use at most ${descriptionLimit} characters to describe your meal` :
        `Za opis obroka upotrijebi najviše ${descriptionLimit} znakova`;

      await finishExpiredAIMealClaim(transaction, claimSnapshot);
      rejectPendingAIMeal(transaction, mealReference, message);
      return { status: "invalid-input" };
    }

    if (text.length === 0 && !hasImage) {
      await finishExpiredAIMealClaim(transaction, claimSnapshot);
      rejectPendingAIMeal(
        transaction,
        mealReference,
        getMealGenerationError(languageCode),
      );
      return { status: "invalid-input" };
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
    ]);

    if (quota.weeklyLimitReached && subscriptionAccess !== "subscribed") {
      // Leave the request pending during verification and remove it if access is denied
      if (subscriptionAccess !== "unchecked") {
        await finishExpiredAIMealClaim(transaction, claimSnapshot);
        transaction.delete(mealReference);
      }
      return { status: subscriptionAccess === "unavailable" ? "subscription-unavailable" : "subscription-required" };
    }

    const activeReservations = recentPending.filter((entry) =>
      entry.claimedAt.toMillis() + AI_MEAL_GENERATION_LEASE_DURATION_MS > nowMillis);
    const weeklySlotsReserved = subscriptionAccess !== "subscribed" && isAIMealWeeklyLimitReached([
      ...quota.retainedAttempts,
      ...activeReservations.map((entry) => entry.claimedAt),
    ], nowMillis);
    if (quota.retryAtMillis === null && weeklySlotsReserved && subscriptionAccess === "unchecked") {
      // Subscribers can proceed while free slots are reserved by requests still running
      return { status: "subscription-required" };
    }

    if (quota.retryAtMillis !== null || weeklySlotsReserved) {
      const message = languageCode === "en" ?
        "Meal limit reached, try later" :
        "Dosegnuto je ograničenje obroka, pokušaj kasnije";

      await finishExpiredAIMealClaim(transaction, claimSnapshot);
      rejectPendingAIMeal(transaction, mealReference, message);

      return {
        status: "rate-limited",
        retryAtMillis: quota.retryAtMillis ?? nowMillis + AI_MEAL_ROLLING_WINDOW_MS,
        message,
      };
    }

    const previousClaimedAt = claimSnapshot.data()?.claimedAt;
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
  message: string,
): void {
  transaction.update(mealReference, {
    isLoading: false,
    errors: [message],
    metadata: { methodOfCreation: "ai" },
    aiGenerationLanguage: FieldValue.delete(),
    aiGenerationRequestedAt: FieldValue.delete(),
  });
}

/** Moves a claimed attempt to its outcome and releases the reservation in the same transaction */
export async function recordAIMealOutcome(
  transaction: Transaction,
  claimReference: DocumentReference<DocumentData>,
  claimedAt: Timestamp,
  outcome: "successful" | "failed",
): Promise<void> {
  const outcomeReference = claimReference.parent.doc(outcome);
  const pendingReference = claimReference.parent.doc(AI_MEAL_PENDING_DOCUMENT_ID);
  const [completed, pending] = await Promise.all([
    transaction.get(outcomeReference),
    transaction.get(pendingReference),
  ]);
  const reservations: AIMealReservation[] = pending.data()?.reservations ?? [];

  transaction.set(outcomeReference, {
    done: retainAIMealAttempts([...(completed.data()?.done ?? []), claimedAt], completed.readTime.toMillis()),
  });
  transaction.set(pendingReference, {
    reservations: reservations.filter((entry) => entry.mealId !== claimReference.id),
  });
  transaction.delete(claimReference);
}

/** Records a previously started request that expired before a retry or cleanup */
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
): Promise<boolean> {
  const claimReference = getAIMealGenerationClaimReference(mealReference);
  const deletionReference = mealReference.firestore.collection(ACCOUNT_DELETION_JOBS).doc(claimReference.parent.parent!.id);

  return mealReference.firestore.runTransaction<boolean>(async (transaction) => {
    const [claimSnapshot, deletion] = await Promise.all([
      transaction.get(claimReference),
      transaction.get(deletionReference),
    ]);
    const claim = claimSnapshot.data();
    if (deletion.exists || claim?.leaseId !== leaseId || !(claim.claimedAt instanceof Timestamp) ||
      !(claim.expiresAt instanceof Timestamp) || claim.expiresAt.toMillis() <= claimSnapshot.readTime.toMillis()) {
      return false;
    }

    const mealSnapshot = await transaction.get(mealReference);
    const mealData = mealSnapshot.data();

    const isPending = isPendingAIMeal(mealData);
    await recordAIMealOutcome(transaction, claimReference, claim.claimedAt, isPending ? outcome : "failed");
    if (isPending) {
      transaction.update(mealReference, updates);
    }

    return isPending;
  });
}

/** Uploads the image buffer without blocking Gemini generation */
export async function uploadAIMealImage(
  userId: string,
  mealId: string,
  image: InlineMealImage,
): Promise<UploadedMealImage> {
  const storagePath = `users/${userId}/meal-images/${mealId}.webp`;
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

/** Finishes one expired callable request unless it already completed */
export async function failExpiredAIMealRequest(
  mealReference: DocumentReference<DocumentData>,
  cutoff: Timestamp,
): Promise<boolean> {
  const claimReference = getAIMealGenerationClaimReference(mealReference);
  const userReference = claimReference.parent.parent!;
  const deletionReference = mealReference.firestore.collection(ACCOUNT_DELETION_JOBS).doc(userReference.id);

  return mealReference.firestore.runTransaction<boolean>(async (transaction) => {
    const [mealSnapshot, deletion] = await Promise.all([
      transaction.get(mealReference),
      transaction.get(deletionReference),
    ]);
    const mealData = mealSnapshot.data();
    const requestedAt = mealData?.aiGenerationRequestedAt;

    if (
      deletion.exists ||
      !isPendingAIMeal(mealData) ||
      !(requestedAt instanceof Timestamp) ||
      requestedAt.toMillis() > cutoff.toMillis()
    ) {
      return false;
    }

    if (isAIMealRequestId(mealReference.id)) {
      const claim = await transaction.get(claimReference);
      const expiresAt = claim.data()?.expiresAt;
      if (expiresAt instanceof Timestamp && expiresAt.toMillis() > mealSnapshot.readTime.toMillis()) {
        return false;
      }
      await finishExpiredAIMealClaim(transaction, claim);
    }

    rejectPendingAIMeal(transaction, mealReference, getMealGenerationError(mealData.aiGenerationLanguage === "hr" ? "hr" : "en"));
    return true;
  });
}

/** Finds and finishes callable requests that remained loading after interruption */
export async function cleanupExpiredAIMealRequests(
  firestore: Firestore,
  now: Date,
): Promise<number> {
  const cutoff = Timestamp.fromMillis(
    now.getTime() - AI_MEAL_REQUEST_TIMEOUT_MS,
  );
  const snapshot = await firestore
    .collectionGroup("meals")
    .where("isLoading", "==", true)
    .where("aiGenerationRequestedAt", "<=", cutoff)
    .limit(AI_MEAL_CLEANUP_LIMIT)
    .get();
  const results = await Promise.all(
    snapshot.docs.map((document) => failExpiredAIMealRequest(
      document.ref,
      cutoff,
    )),
  );
  const failedCount = results.filter(Boolean).length;

  if (failedCount > 0) {
    logger.info("Finished abandoned AI meal requests", {
      failedCount,
    });
  }

  return failedCount;
}

/** Generates, uploads, and persists one callable AI meal request */
export async function processCallableAIMeal(
  userId: string,
  value: unknown,
  verifySubscriptionAccess: () => Promise<Exclude<AIMealSubscriptionAccess, "unchecked">>,
): Promise<AIMealCallableResult> {
  const backendStartedAt = performance.now();
  const input = parseAIMealCallableInput(value);
  const mealReference = getFirestore()
    .collection("users")
    .doc(userId)
    .collection("meals")
    .doc(input.mealId);
  const leaseId = randomUUID();
  let claim = await claimPendingAIMeal(
    mealReference,
    leaseId,
    input.languageCode,
    input.image !== null,
    "unchecked",
  );

  if (claim.status === "subscription-required") {
    const subscriptionAccess = await verifySubscriptionAccess();
    claim = await claimPendingAIMeal(
      mealReference,
      leaseId,
      input.languageCode,
      input.image !== null,
      subscriptionAccess,
    );
  }

  if (claim.status === "busy") {
    return { success: true, pending: true };
  }

  if (claim.status === "not-ready") {
    throw new HttpsError("failed-precondition", "Meal is not ready for generation");
  }

  if (claim.status === "subscription-required") {
    throw new HttpsError("permission-denied", "Weekly free AI meal limit reached", {
      reason: claim.status,
    });
  }

  if (claim.status === "subscription-unavailable") {
    throw new HttpsError("unavailable", "Could not verify subscription access", {
      reason: claim.status,
    });
  }

  if (claim.status === "rate-limited") {
    throw new HttpsError("resource-exhausted", claim.message, {
      retryAtMillis: claim.retryAtMillis,
      reason: claim.status,
    });
  }

  if (claim.status === "invalid-input") {
    return { success: false, failureReason: "validation" };
  }

  const generationStartedAt = performance.now();
  let duration = 0;
  const generationPromise = generateMeal({
    text: claim.text,
    imageBase64: input.image?.base64 ?? null,
    imageContentType: input.image?.contentType ?? null,
  }).finally(() => {
    duration = Math.round(performance.now() - generationStartedAt);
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
    const noFoodInImage = failure instanceof NoFoodInImageError;
    if (!noFoodInImage) {
      logger.write({
        severity: "ERROR",
        message: "AI meal generation failed",
        userId,
        mealId: input.mealId,
        ...getMealGenerationFailureDetails(failure),
      });
    }

    const message = noFoodInImage ?
      getNoFoodInImageError(input.languageCode) :
      getMealGenerationError(input.languageCode);
    await finalizePendingAIMeal(mealReference, leaseId, {
      isLoading: false,
      errors: [message],
      metadata: { methodOfCreation: "ai", duration },
      aiGenerationLanguage: FieldValue.delete(),
      aiGenerationRequestedAt: FieldValue.delete(),
    }, "failed");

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

  const finalized = await finalizePendingAIMeal(mealReference, leaseId, {
    ...generationOutcome.value.meal,
    imageStoragePath: uploadedImage?.storagePath ?? null,
    imageBlurHash: uploadedImage?.blurHash ?? null,
    metadata: {
      methodOfCreation: "ai",
      duration,
      model: generationOutcome.value.modelName,
      attempt: generationOutcome.value.attempt,
    },
    isLoading: false,
    errors: imageUploadFailed ? [getMealImageUploadError(input.languageCode)] : null,
    aiGenerationLanguage: FieldValue.delete(),
    aiGenerationRequestedAt: FieldValue.delete(),
  }, imageUploadFailed ? "failed" : "successful");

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
      attempt: generationOutcome.value.attempt,
      model: generationOutcome.value.modelName,
      durationMs: duration,
      backendDurationMs: Math.round(performance.now() - backendStartedAt),
      foodCount: generationOutcome.value.meal.foods.length,
    },
  };
}
