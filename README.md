# University Course Registration System

A MySQL 8 relational database for a fictional university registrar — departments, students, professors, courses with prerequisites, scheduled sections in classrooms, enrollments with grades, and a trigger-written audit trail. Built over six weekly milestones (Nov–Dec 2026) for CSCY 3200 Database Systems at Southern Utah University by a team of three: **Pedro Fernandes, Guilherme Alves, and Sabrina Shehreen**. All data is fictional (254 seeded rows); there are no real users and no production deployment.

![Entity-relationship diagram](assets/erd.jpg)

## Architecture

- **9 tables, 3NF** — 8 business entities plus `EnrollmentAudit` (trigger-written, intentionally no FK so audit history can never block enrollment changes)
- **9 views** — course catalog/seat availability, analytical reports, masked student directory, `USER()`-filtered professor/student views
- **6 stored procedures** — transaction-safe register/drop/record-grade (`SELECT ... FOR UPDATE` row locking, READ COMMITTED, rollback handler) plus authenticated self-service variants
- **7 triggers** — room-capacity and enrollment state-machine validation (`SIGNAL SQLSTATE '45000'`), audit logging, delete protection
- **5 RBAC roles** with least-privilege, column-level grants and 5 demo accounts
- **3 composite secondary indexes**, tuned with `EXPLAIN ANALYZE`
- One idempotent `master_build.sql` (9 sections) rebuilds everything from scratch and ends with a 57-check self-verification suite (PASS/FAIL table + verdict row)

## My contributions (Sabrina Shehreen)

- **Week 3 — analytical SQL suite + course catalog view:** six-table student transcript (LEFT JOINs, COALESCE, CASE), section utilization with `RANK()`/`DENSE_RANK()`, running earned credits with `SUM() OVER`, department grade outcomes (conditional aggregation, `TIMESTAMPDIFF`), a three-stage CTE assigning academic standing from GPA, live seat-availability view, `NOT EXISTS` prerequisite check.
- **Week 5 — security and performance tuning:** 5 RBAC roles with column-level grants, masked PII directory view, `USER()`-filtered professor/student views, authenticated self-service procedures, 3 composite indexes with `EXPLAIN ANALYZE` before/after profiling, and a mysqldump backup/restore procedure.

Schema design, Week 4 transaction/trigger work, and Week 6 integration were team work, co-built with Pedro and Guilherme.

## Results (measured)

- **Concurrency:** concurrent requests for the last seat in a section serialized correctly — exactly one `SUCCESS`, the next `FULL`, final enrollment 15/15, no overbooking.
- **Verification:** 45 Week 5 checks passed on MySQL 8.4.13 across two isolated instances — idempotent rerun, positive/negative privilege tests per role, a real InnoDB lock wait, audit attribution to the real caller, and a dump restored on an independent instance with matching row counts and SHA-256 digests.
- **Performance:** on a 100,000-row audit benchmark, one composite index turned a full table scan (optimizer cost **9,425**, 100,000 rows read to return 11) into an index range scan (cost **5.21**, 11 rows read) — roughly a **1,800x reduction in optimizer cost**.

| Before index (table scan) | After index (range scan) |
|---|---|
| ![EXPLAIN ANALYZE before](assets/explain-analyze-before-index.png) | ![EXPLAIN ANALYZE after](assets/explain-analyze-after-index.png) |

Masked public directory — the public role sees only this view, never the raw `Students` table (direct access returns MySQL error 1142):

![Masked student directory](assets/masked-student-directory.png)

## Quick start

Requirements: MySQL 8.0+ (developed/verified on 8.4.13 Community Server), root or admin access.

1. Open `master_build.sql` and replace every `CHANGE_ME_demo_password` placeholder with your own demo passwords (lab accounts only — never reuse real credentials).
2. Run the whole script: `mysql -u root -p < master_build.sql` (or Execute Script in MySQL Workbench).
3. It drops/recreates the `university_registration` database, seeds fictional data, builds views/procedures/triggers/roles/indexes, and finishes with the self-verification results table.

## Repository structure

```
master_build.sql   # single idempotent build script (9 sections)
assets/            # ERD + Workbench evidence screenshots
README.md
```

## Limitations

- Academic project with fictional data; no application/API layer yet.
- Demo accounts are for local lab use; set your own passwords (see Quick start).
- Room/time conflict detection for sections was out of scope.
