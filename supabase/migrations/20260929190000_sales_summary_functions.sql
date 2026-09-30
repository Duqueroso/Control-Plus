CREATE OR REPLACE FUNCTION public.get_sales_summary(
  p_start_at TIMESTAMPTZ DEFAULT NULL,
  p_end_at TIMESTAMPTZ DEFAULT NULL
)
RETURNS TABLE (
  sales_count BIGINT,
  total_sales NUMERIC,
  units_sold BIGINT,
  estimated_profit NUMERIC,
  cancelled_count BIGINT,
  cancelled_amount NUMERIC
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
  SELECT
    COUNT(*) FILTER (WHERE s.status = 'completed') AS sales_count,
    COALESCE(SUM(s.total) FILTER (WHERE s.status = 'completed'), 0) AS total_sales,
    COALESCE((
      SELECT SUM(si.quantity)::BIGINT
      FROM public.sale_items si
      INNER JOIN public.sales completed_sale ON completed_sale.id = si.sale_id
      WHERE completed_sale.status = 'completed'
        AND (p_start_at IS NULL OR completed_sale.created_at >= p_start_at)
        AND (p_end_at IS NULL OR completed_sale.created_at < p_end_at)
    ), 0) AS units_sold,
    COALESCE((
      SELECT SUM((si.unit_price - COALESCE(p.purchase_price, 0)) * si.quantity)
      FROM public.sale_items si
      INNER JOIN public.sales completed_sale ON completed_sale.id = si.sale_id
      LEFT JOIN public.products p ON p.id = si.product_id
      WHERE completed_sale.status = 'completed'
        AND (p_start_at IS NULL OR completed_sale.created_at >= p_start_at)
        AND (p_end_at IS NULL OR completed_sale.created_at < p_end_at)
    ), 0) AS estimated_profit,
    COUNT(*) FILTER (WHERE s.status = 'cancelled') AS cancelled_count,
    COALESCE(SUM(s.total) FILTER (WHERE s.status = 'cancelled'), 0) AS cancelled_amount
  FROM public.sales s
  WHERE (p_start_at IS NULL OR s.created_at >= p_start_at)
    AND (p_end_at IS NULL OR s.created_at < p_end_at);
$$;

CREATE OR REPLACE FUNCTION public.get_monthly_sales_summary(p_year INTEGER)
RETURNS TABLE (
  month INTEGER,
  sales_count BIGINT,
  total_sales NUMERIC
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
  SELECT
    EXTRACT(MONTH FROM s.created_at AT TIME ZONE 'America/Bogota')::INTEGER AS month,
    COUNT(*) AS sales_count,
    COALESCE(SUM(s.total), 0) AS total_sales
  FROM public.sales s
  WHERE s.status = 'completed'
    AND s.created_at >= (make_date(p_year, 1, 1)::TIMESTAMP AT TIME ZONE 'America/Bogota')
    AND s.created_at < (make_date(p_year + 1, 1, 1)::TIMESTAMP AT TIME ZONE 'America/Bogota')
  GROUP BY EXTRACT(MONTH FROM s.created_at AT TIME ZONE 'America/Bogota')
  ORDER BY month;
$$;

GRANT EXECUTE ON FUNCTION public.get_sales_summary(TIMESTAMPTZ, TIMESTAMPTZ) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_monthly_sales_summary(INTEGER) TO authenticated;
