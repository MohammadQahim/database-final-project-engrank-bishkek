# Backup and Restore Strategy: EngRank Bishkek

## 1. What we protect

The `engrank` database: 11 tables, the `center_quality` view, the `enroll_student` procedure and 33 indexes. Payments and exam results are the most important data, because they cannot be recreated.

## 2. Strategy

| What | How | When | Kept for |
|---|---|---|---|
| **Full backup** | `pg_dump` in custom format (`-F c`, compressed) | Every day at 23:00 (`backup_engrank.bat` + Windows Task Scheduler) | Last 7 days |
| **Before big changes** | Manual backup in pgAdmin | Before changing the schema or importing data | Until the change is checked |
| **Copy off the computer** | Copy the newest `.backup` file to a USB drive or cloud | Once a week | 4 weeks |
| **Restore test** | Restore into `engrank_restore` and run `verify_restore.sql` | Once a month | — |

**Why `pg_dump` custom format:** it is compressed (our database is 4.9 MB as a backup file), it can restore one table only if needed, and it works while people are using the database.

**Recovery goal:** if the database is lost, at most 1 day of data is lost (last nightly backup), and it can be restored in a few minutes.

## 3. Backup in pgAdmin

1. Right-click **engrank → Backup...**
2. **Filename:** e.g. `C:\engrank_backups\engrank.backup`
3. **Format:** Custom
4. Click **Backup**. Wait for "Backup completed" at the bottom right.

Command line (same result):
```
pg_dump -U postgres -h localhost -F c -f engrank.backup engrank
```

## 4. Restore in pgAdmin

1. Right-click **Databases → Create → Database** and name it `engrank_restore`.
2. Right-click **engrank_restore → Restore...**
3. **Filename:** choose `engrank.backup`
4. Click **Restore**.

Command line:
```
createdb -U postgres engrank_restore
pg_restore -U postgres -h localhost -d engrank_restore engrank.backup
```

## 5. Check the restore

Run `verify_restore.sql` in **both** `engrank` and `engrank_restore`. The row counts, total payments, average exam score, number of indexes and best center must be **exactly the same**.

Test result:

| Check | engrank | engrank_restore |
|---|---|---|
| Students | 301 500 | 301 500 |
| Enrollments | 1 769 | 1 769 |
| Total payments (KGS) | 19 725 250 | 19 725 250 |
| Indexes | 33 | 33 |
| Best center | Manas Language Institute | Manas Language Institute |

## 6. Export data to CSV (data migration)

To give the ranking to someone using Excel: run
`SELECT * FROM center_quality ORDER BY quality_score DESC;`
then click **Download (⬇)** in the Data Output toolbar to save it as CSV.

Command line:
```
psql -U postgres -d engrank -c "\copy (SELECT * FROM center_quality ORDER BY quality_score DESC) TO 'ranking.csv' CSV HEADER"
```

## 7. Note

`pg_dump` does not back up users and roles (they belong to the whole server, not one database). To back them up too:
```
pg_dumpall -U postgres --roles-only -f roles.sql
```
