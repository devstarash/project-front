-- 1. Продажи по кварталам и количество чеков
SELECT
    p.year AS "Год",
    p.quarter AS "Квартал",
    SUM(CASE WHEN t.external_id = 211 THEN f.amount::numeric ELSE 0 END) AS "Сумма наличными",
    SUM(CASE WHEN t.external_id = 216 THEN f.amount::numeric ELSE 0 END) AS "Сумма безналичными",
    SUM(CASE WHEN t.external_id NOT IN (211, 216, 218) THEN f.amount::numeric ELSE 0 END) AS "Прочие суммы",
    COALESCE(SUM(f.receipt_count), 0) AS "Количество чеков"
FROM public.dim_periods AS p
LEFT JOIN public.fact_sales AS f ON f.period_id = p.id
LEFT JOIN public.dim_payment_types AS t ON t.id = f.payment_type_id
GROUP BY p.year, p.quarter
ORDER BY p.year, p.quarter;

-- 2. Сравнение одинаковых месяцев 2021 и 2022 годов
WITH monthly_sales AS (
    SELECT
        p.year,
        p.month,
        SUM(CASE WHEN t.external_id = 211 THEN f.amount::numeric ELSE 0 END) AS cash_amount,
        SUM(CASE WHEN t.external_id = 216 THEN f.amount::numeric ELSE 0 END) AS cashless_amount
    FROM public.dim_periods AS p
    LEFT JOIN public.fact_sales AS f ON f.period_id = p.id
    LEFT JOIN public.dim_payment_types AS t ON t.id = f.payment_type_id
    WHERE p.year IN (2021, 2022)
    GROUP BY p.year, p.month
)
SELECT
    prev.year AS "Год прошлый",
    prev.month AS "Месяц прошлый",
    curr.year AS "Год текущий",
    curr.month AS "Месяц текущий",
    prev.cash_amount AS "Сумма прошлая наличными",
    prev.cashless_amount AS "Сумма прошлая безналичными",
    curr.cash_amount AS "Сумма текущая наличными",
    curr.cashless_amount AS "Сумма текущая безналичными"
FROM monthly_sales AS prev
JOIN monthly_sales AS curr ON curr.month = prev.month
WHERE prev.year = 2021 AND curr.year = 2022
ORDER BY prev.month;

-- 3. Сравнение годовой выручки после вычета банковской комиссии
WITH annual_sales AS (
    SELECT
        p.year,
        SUM(f.amount::numeric) AS sales_amount,
        SUM(
            CASE
                WHEN t.external_id = 216
                    THEN ROUND(f.amount::numeric * (c.rate_percent / 100), 2)
                ELSE 0
            END
        ) AS commission_amount
    FROM public.fact_sales AS f
    JOIN public.dim_periods AS p ON p.id = f.period_id
    JOIN public.dim_payment_types AS t ON t.id = f.payment_type_id
    JOIN public.dim_bank_commissions AS c ON c.year = p.year
    WHERE p.year IN (2021, 2022)
      AND t.external_id != 218  
    GROUP BY p.year
)
SELECT
   prev.year AS "Год прошлый",
   prev.sales_amount - prev.commission_amount AS "Итоговая сумма выручки прошлая",
    curr.year AS "Год текущий",
    curr.sales_amount - curr.commission_amount AS "Итоговая сумма выручки текущая"
FROM annual_sales AS prev
JOIN annual_sales AS curr ON curr.year = prev.year + 1
WHERE prev.year = 2021;