<!-- GSD:project-start source:PROJECT.md -->

## Project

**SAIC CAMPUS**

SAIC CAMPUS is a centralized digital campus management and academic companion platform built exclusively for SAIC Institute of Management and Technology. It connects students, teachers, and college administration across three coordinated surfaces powered by a single API-first backend: a unified Flutter mobile application (Android & iOS, serving both Student and Teacher experiences via role-based navigation and permissions) and HTML/CSS/JavaScript web portals and an admin dashboard, backed by a PHP REST API and MySQL/MariaDB.

**Core Value:** Verified students and authorized teachers always see accurate, strictly scoped academic information — routines, attendance, assignments, resources, notices, and results — while college administration retains transactional, auditable control over verification, academic structures, and publication.

### Constraints

- **Database:** MySQL/MariaDB with SQL schema and PHP database scripts under `backend-php/database/`. Preserve existing contracts and schema unless explicitly requested.
- **Branding Integrity (SRS §10.1):** Do not invent official SAIC logos or claim unofficial brand colors are approved; isolate theme tokens (`SaicTheme`) for clean swap when official assets arrive.
- **Grading Configurability (SRS §4.7):** Never assume identical grading rules across Diploma and BSc; model assessment/grading schemas in the database.
- **Security & Privacy (SRS §8.10, §11.3):** Sensitive student College ID images and private attachments must never use public unauthenticated URLs; passwords/tokens must never reside in ordinary Drift tables; server enforces all ownership and RBAC checks.
- **Release Safety (SRS §13.3):** Production deployments, external billing, production migrations, and store publication require explicit human approval.

<!-- GSD:project-end -->

<!-- GSD:stack-start source:STACK.md -->

## Technology Stack

Flutter and Dart for mobile, flutter_bloc (BLoC/Cubit) for state, GoRouter for navigation and Dio for API calls. PHP 8.1+ and PDO support the REST API with MySQL/MariaDB. Web pages use HTML, CSS and JavaScript.
<!-- GSD:stack-end -->

<!-- GSD:conventions-start source:CONVENTIONS.md -->

## Conventions

Reuse existing SAIC theme tokens and shared widgets. Keep feature changes focused, preserve localization and run relevant tests and analysis.
<!-- GSD:conventions-end -->

<!-- GSD:architecture-start source:ARCHITECTURE.md -->

## Architecture

The Flutter app lives in `mobile/`. The PHP API and web interfaces live in `backend-php/`, with web assets under `public/assets/` and database scripts under `database/`. CI verifies PHP and Flutter independently.
<!-- GSD:architecture-end -->

<!-- GSD:skills-start source:skills/ -->

## Project Skills

No project skills found. Add skills to any of: `.agents/skills/`, `.agents/skills/`, `.cursor/skills/`, `.github/skills/`, or `.codex/skills/` with a `SKILL.md` index file.
<!-- GSD:skills-end -->

<!-- GSD:workflow-start source:GSD defaults -->

## GSD Workflow Enforcement

Before using Edit, Write, or other file-changing tools, start work through a GSD command so planning artifacts and execution context stay in sync.

Use these entry points:
- `/gsd-fast` for a trivial task inline, with no subagents and no PLAN.md
- `/gsd-quick` for small fixes, doc updates, and ad-hoc tasks
- `/gsd-debug` for investigation and bug fixing
- `/gsd-execute-phase` for planned phase work

Do not make direct repo edits outside a GSD workflow unless the user explicitly asks to bypass it.
<!-- GSD:workflow-end -->

<!-- GSD:profile-start -->

## Developer Profile

> Profile not yet configured. Run `/gsd-profile-user` to generate your developer profile.
> This section is managed by `generate-claude-profile` -- do not edit manually.
<!-- GSD:profile-end -->
