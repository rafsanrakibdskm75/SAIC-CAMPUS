import { Router } from 'express';
import { z } from 'zod';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import { cache } from '../services/cache.service.js';

export const boardResultsRouter = Router();

export const BTEB_CURRICULUMS = [
  { id: 'diploma_in_engineering', label: 'Diploma in Engineering', defaultRegulation: '2022' },
  { id: 'ssc_vocational', label: 'SSC (Vocational)', defaultRegulation: '2022' },
  { id: 'dakhil_vocational', label: 'Dakhil (Vocational)', defaultRegulation: '2022' },
  { id: 'diploma_in_engineering_army', label: 'Diploma in Engineering (Army)', defaultRegulation: '2022' },
  { id: 'diploma_in_engineering_naval', label: 'Diploma in Engineering (Naval)', defaultRegulation: '2022' },
  { id: 'diploma_in_textile_engineering', label: 'Diploma in Textile Engineering', defaultRegulation: '2022' },
  { id: 'diploma_in_tourism_and_hospitality', label: 'Diploma in Tourism And Hospitality', defaultRegulation: '2022' },
  { id: 'diploma_in_agriculture', label: 'Diploma in Agriculture', defaultRegulation: '2022' },
  { id: 'diploma_in_fisheries', label: 'Diploma in Fisheries', defaultRegulation: '2022' },
  { id: 'diploma_in_forestry', label: 'Diploma in Forestry', defaultRegulation: '2022' },
  { id: 'diploma_in_livestock', label: 'Diploma in Livestock', defaultRegulation: '2022' },
  { id: 'certificate_in_marine_trade', label: 'Certificate In Marine Trade', defaultRegulation: '0' },
  { id: 'diploma_in_medical_technology', label: 'Diploma in Medical Technology', defaultRegulation: '2022' },
  { id: 'hsc_bm', label: 'HSC (BMT)', defaultRegulation: '0' },
  { id: 'hsc_vocational', label: 'HSC (Vocational)', defaultRegulation: '2022' },
  { id: 'advanced_certificate_course', label: 'Advanced Certificate Course', defaultRegulation: '0' },
  { id: 'national_skill_standard_basic_certificate_course', label: 'National Skill Standard Basic Certificate Course', defaultRegulation: '0' },
  { id: 'one_year_certificate_course', label: 'One Year Certificate Course', defaultRegulation: '0' },
  { id: 'diploma_in_commerce', label: 'Diploma in Commerce', defaultRegulation: '2022' },
  { id: 'certificate_in_medical_ultrasound', label: 'Certificate In Medical Ultrasound', defaultRegulation: '0' },
];

/**
 * Extracts a balanced JSON object starting right at the `{` matched by `"result":(\{)(?="roll":)`
 * inside Next.js React Server Component (`text/x-component`) response streams.
 */
function extractEmbeddedResultJson(rscText) {
  const match = /"result":(\{)(?="roll":)/.exec(rscText);
  if (!match || match.index === undefined) return null;

  const start = match.index + '"result":'.length;
  let depth = 0;
  let inString = false;
  let escaped = false;

  for (let i = start; i < rscText.length; i += 1) {
    const ch = rscText[i];
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (ch === '\\') {
        escaped = true;
      } else if (ch === '"') {
        inString = false;
      }
      continue;
    }
    if (ch === '"') {
      inString = true;
    } else if (ch === '{') {
      depth += 1;
    } else if (ch === '}') {
      depth -= 1;
      if (depth === 0) {
        const rawJson = rscText.slice(start, i + 1);
        return JSON.parse(rawJson);
      }
    }
  }
  return null;
}

boardResultsRouter.get('/board-results/exams', (_req, res) => {
  return ok(res, { exams: BTEB_CURRICULUMS });
});

boardResultsRouter.get(
  '/board-results/lookup',
  asyncHandler(async (req, res) => {
    const schema = z.object({
      roll: z.string().trim().regex(/^\d{6,10}$/, 'Roll must be a 6 to 10 digit BTEB roll number'),
      curriculum: z
        .string()
        .trim()
        .regex(/^[a-z0-9_]+$/, 'Invalid curriculum identifier')
        .default('diploma_in_engineering'),
      regulation: z
        .string()
        .trim()
        .regex(/^\d{1,4}$/, 'Regulation must be numeric (e.g. 2022, 2016, 2010, or 0)')
        .default('2022'),
    });

    const parsed = schema.safeParse(req.query);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Invalid roll, curriculum, or regulation', parsed.error.flatten().fieldErrors);
    }

    const { roll, curriculum, regulation } = parsed.data;
    const cacheKey = `bteb:${roll}:${curriculum}:${regulation}`;
    const cached = cache.get(cacheKey);
    if (cached) {
      return ok(res, { ...cached, cached: true });
    }

    const upstreamUrl = `https://btebresultszone.com/results/${encodeURIComponent(roll)}?curriculum=${encodeURIComponent(curriculum)}&regulation=${encodeURIComponent(regulation)}`;

    let upstreamRes;
    try {
      upstreamRes = await fetch(upstreamUrl, {
        method: 'GET',
        headers: {
          accept: '*/*',
          'accept-language': 'en-US,en;q=0.9',
          rsc: '1',
          'user-agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
        },
        signal: AbortSignal.timeout(15_000),
      });
    } catch (err) {
      return fail(
        res,
        502,
        'UPSTREAM_UNREACHABLE',
        `Could not reach BTEB Results Zone: ${err instanceof Error ? err.message : 'network error'}`,
      );
    }

    if (!upstreamRes.ok) {
      return fail(res, 502, 'UPSTREAM_ERROR', `BTEB Results Zone responded with HTTP ${upstreamRes.status}`);
    }

    const text = await upstreamRes.text();
    const rawResult = extractEmbeddedResultJson(text);
    if (!rawResult) {
      return fail(
        res,
        404,
        'RESULT_NOT_FOUND',
        `No BTEB result found for Roll ${roll} (${curriculum}, regulation ${regulation}).`,
      );
    }

    const picked = {
      roll: rawResult.roll ?? roll,
      curriculumId: rawResult.curriculumId ?? curriculum,
      regulation: rawResult.regulation ?? regulation,
      deptCode: rawResult.deptCode ?? null,
      institute: rawResult.institute ?? null,
      currentFailedSubjects: rawResult.currentFailedSubjects ?? [],
      semesterResults: rawResult.semesterResults ?? [],
      latestResults: rawResult.latestResults ?? null,
      sourceUrl: upstreamUrl,
    };

    cache.set(cacheKey, picked, 10 * 60 * 1000);
    return ok(res, { ...picked, cached: false });
  }),
);
