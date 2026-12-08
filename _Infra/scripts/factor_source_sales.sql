USE [Front];
SET NOCOUNT ON;

DROP TABLE IF EXISTS #sales;
DROP TABLE IF EXISTS #tmp_list;

CREATE TABLE #tmp_list (
    start_period date
);

DECLARE @month date, @last_sale date;

SELECT
    @month = MIN(TicketDate),
    @last_sale = MAX(TicketDate)
FROM dbo.vw_SalesTicketInfo;


SET @month = DATEFROMPARTS(YEAR(@month), MONTH(@month), 1);

WHILE @month <= @last_sale
BEGIN
    INSERT INTO #tmp_list (start_period) VALUES (@month);
    SET @month = DATEADD(month, 1, @month);
END;

-- Собираем товарные позиции чеков
WITH ticket_lines AS (
    SELECT
        m.start_period AS month_start,
        COALESCE(s.CompanyID, 0) AS company_code,
        COALESCE(v.PaymentTypeID, 0) AS payment_code,
        v.Amount AS amount,
        COALESCE(j.discountamount, 0) AS discount_amount,

        -- будем много айтемов нужно брать номер 1, чтобы правильно поссчитать чеки
        ROW_NUMBER() OVER (
            PARTITION BY CAST(v.TicketDate AS date), v.DepartmentID, v.TicketNumber
            ORDER BY s.CompanyID DESC, v.ID
        ) AS line_no

    FROM dbo.vw_SalesTicketInfo AS v

    -- Находим месяц продажи
    JOIN #tmp_list AS m
        ON v.TicketDate >= m.start_period
       AND v.TicketDate < DATEADD(month, 1, m.start_period)

    -- Получаем скидку по позиции чека
    JOIN dbo.journal AS j ON j.transnumber = v.ID

    -- Определяем организацию через склад
    LEFT JOIN dbo.storages AS s ON s.id = v.StorageID

    WHERE v.Status = 0
      AND v.PreviewGroupType = 'POS'
)

-- 3. Сохраняем итоги за месяц по организации и способу оплаты
SELECT
    month_start,
    company_code,
    payment_code,
    SUM(amount) AS amount,
    SUM(discount_amount) AS discount_amount,
    SUM(CASE WHEN line_no = 1 THEN 1 ELSE 0 END) AS receipt_count
INTO #sales
FROM ticket_lines
GROUP BY month_start, company_code, payment_code;




SELECT CONCAT(
    'INSERT INTO public.fact_sales ',
    '(company_id, period_id, payment_type_id, amount, discount_amount, receipt_count) VALUES (',

    '(SELECT id FROM public.dim_companies WHERE external_id = ',
    company_code, '), ',

    '(SELECT id FROM public.dim_periods WHERE year = ',
    YEAR(month_start), ' AND month = ', MONTH(month_start), '), ',

    '(SELECT id FROM public.dim_payment_types WHERE external_id = ',
    payment_code, '), ',

    amount, ', ', discount_amount, ', ', receipt_count, ');'
) AS [sql]
FROM #sales
ORDER BY month_start, company_code, payment_code;


SELECT
    SUM(amount) AS total_amount,
    SUM(discount_amount) AS total_discount,
    SUM(receipt_count) AS total_receipts
FROM #sales;