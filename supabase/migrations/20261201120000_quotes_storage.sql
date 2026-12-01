CREATE SEQUENCE public.quote_number_seq START WITH 1;

CREATE TABLE public.quotes (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  quote_number TEXT NOT NULL UNIQUE,
  created_by UUID NOT NULL REFERENCES public.profiles(id),
  customer_name TEXT NOT NULL,
  customer_email TEXT NOT NULL DEFAULT '',
  customer_phone TEXT NOT NULL DEFAULT '',
  total NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (total >= 0),
  valid_until DATE NOT NULL DEFAULT (CURRENT_DATE + 8),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.quote_items (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  quote_id UUID NOT NULL REFERENCES public.quotes(id) ON DELETE CASCADE,
  product_id UUID REFERENCES public.products(id) ON DELETE SET NULL,
  product_name TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  unit_price NUMERIC(12, 2) NOT NULL CHECK (unit_price >= 0),
  total NUMERIC(12, 2) NOT NULL CHECK (total >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_quotes_updated_at ON public.quotes(updated_at DESC);
CREATE INDEX idx_quote_items_quote ON public.quote_items(quote_id);

CREATE TRIGGER quotes_updated_at
  BEFORE UPDATE ON public.quotes
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at();

ALTER TABLE public.quotes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quote_items ENABLE ROW LEVEL SECURITY;

GRANT USAGE, SELECT ON SEQUENCE public.quote_number_seq TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.quotes TO authenticated;
GRANT SELECT, INSERT, DELETE ON public.quote_items TO authenticated;

CREATE POLICY "Authenticated users can view quotes"
  ON public.quotes FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "Authenticated users can create quotes"
  ON public.quotes FOR INSERT
  TO authenticated
  WITH CHECK (created_by = auth.uid());

CREATE POLICY "Authenticated users can update quotes"
  ON public.quotes FOR UPDATE
  TO authenticated
  USING (true)
  WITH CHECK (true);

CREATE POLICY "Authenticated users can view quote items"
  ON public.quote_items FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "Authenticated users can create quote items"
  ON public.quote_items FOR INSERT
  TO authenticated
  WITH CHECK (true);

CREATE POLICY "Authenticated users can replace quote items"
  ON public.quote_items FOR DELETE
  TO authenticated
  USING (true);

CREATE OR REPLACE FUNCTION public.save_quote(
  p_quote_id UUID,
  p_customer_name TEXT,
  p_customer_email TEXT,
  p_customer_phone TEXT,
  p_valid_until DATE,
  p_items JSONB
)
RETURNS TABLE (quote_id UUID, quote_number TEXT, valid_until DATE)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_quote_id UUID;
  v_quote_number TEXT;
  v_valid_until DATE;
  v_total NUMERIC(12, 2);
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión para guardar una cotización';
  END IF;

  IF p_customer_name IS NULL OR btrim(p_customer_name) = '' THEN
    RAISE EXCEPTION 'El nombre del cliente es obligatorio';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'La cotización debe incluir una lista de productos';
  END IF;

  IF jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'La cotización debe incluir al menos un producto';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_items) AS item(
      product_name TEXT,
      unit_price NUMERIC,
      quantity INTEGER
    )
    WHERE item.product_name IS NULL
      OR btrim(item.product_name) = ''
      OR item.unit_price IS NULL
      OR item.unit_price < 0
      OR item.quantity IS NULL
      OR item.quantity < 1
  ) THEN
    RAISE EXCEPTION 'Uno o más productos tienen datos inválidos';
  END IF;

  SELECT COALESCE(SUM(item.unit_price * item.quantity), 0)
    INTO v_total
  FROM jsonb_to_recordset(p_items) AS item(
    unit_price NUMERIC,
    quantity INTEGER
  );

  v_valid_until := COALESCE(p_valid_until, CURRENT_DATE + 8);

  IF p_quote_id IS NULL THEN
    v_quote_number := 'COT-' || lpad(nextval('public.quote_number_seq')::TEXT, 3, '0');

    INSERT INTO public.quotes (
      quote_number,
      created_by,
      customer_name,
      customer_email,
      customer_phone,
      total,
      valid_until
    )
    VALUES (
      v_quote_number,
      auth.uid(),
      btrim(p_customer_name),
      COALESCE(p_customer_email, ''),
      COALESCE(p_customer_phone, ''),
      v_total,
      v_valid_until
    )
    RETURNING id INTO v_quote_id;
  ELSE
    UPDATE public.quotes AS quote
    SET customer_name = btrim(p_customer_name),
        customer_email = COALESCE(p_customer_email, ''),
        customer_phone = COALESCE(p_customer_phone, ''),
        total = v_total,
        valid_until = v_valid_until
    WHERE quote.id = p_quote_id
    RETURNING quote.id, quote.quote_number
      INTO v_quote_id, v_quote_number;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'No se encontró la cotización que intentas editar';
    END IF;

    DELETE FROM public.quote_items AS item
    WHERE item.quote_id = v_quote_id;
  END IF;

  INSERT INTO public.quote_items (
    quote_id,
    product_id,
    product_name,
    description,
    quantity,
    unit_price,
    total
  )
  SELECT
    v_quote_id,
    item.product_id,
    item.product_name,
    COALESCE(item.description, ''),
    item.quantity,
    item.unit_price,
    item.unit_price * item.quantity
  FROM jsonb_to_recordset(p_items) AS item(
    product_id UUID,
    product_name TEXT,
    description TEXT,
    unit_price NUMERIC,
    quantity INTEGER
  );

  RETURN QUERY SELECT v_quote_id, v_quote_number, v_valid_until;
END;
$$;

GRANT EXECUTE ON FUNCTION public.save_quote(UUID, TEXT, TEXT, TEXT, DATE, JSONB)
  TO authenticated;
