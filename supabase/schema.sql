-- ============================================
-- Control+ Database Schema
-- Sistema ERP/POS para Papelería
-- ============================================

-- Enable UUID extension
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ============================================
-- ENUMS
-- ============================================

CREATE TYPE user_role AS ENUM ('admin', 'employee');
CREATE TYPE payment_method AS ENUM ('cash', 'transfer', 'qr', 'card');
CREATE TYPE sale_status AS ENUM ('completed', 'cancelled', 'refunded');
CREATE TYPE cash_register_status AS ENUM ('open', 'closed');
CREATE TYPE cash_movement_type AS ENUM ('income', 'expense');

-- ============================================
-- USERS (extends Supabase auth.users)
-- ============================================

CREATE TABLE public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    role user_role NOT NULL DEFAULT 'employee',
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================
-- CATEGORIES
-- ============================================

CREATE TABLE public.categories (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name TEXT NOT NULL UNIQUE,
    description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================
-- PRODUCTS
-- ============================================

CREATE TABLE public.products (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL UNIQUE,
    description TEXT,
    image_url TEXT,
    category_id UUID NOT NULL REFERENCES public.categories(id),
    purchase_price NUMERIC(12, 2) NOT NULL DEFAULT 0,
    sale_price NUMERIC(12, 2) NOT NULL DEFAULT 0,
    stock INTEGER NOT NULL DEFAULT 0,
    min_stock INTEGER NOT NULL DEFAULT 5,
    inventory_tracked BOOLEAN NOT NULL DEFAULT true,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================
-- SALES
-- ============================================

CREATE TABLE public.sales (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id),
    total NUMERIC(12, 2) NOT NULL DEFAULT 0,
    payment_method payment_method NOT NULL,
    status sale_status NOT NULL DEFAULT 'completed',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================
-- SALE ITEMS
-- ============================================

CREATE TABLE public.sale_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    sale_id UUID NOT NULL REFERENCES public.sales(id) ON DELETE CASCADE,
    product_id UUID NOT NULL REFERENCES public.products(id),
    quantity INTEGER NOT NULL,
    unit_price NUMERIC(12, 2) NOT NULL,
    total NUMERIC(12, 2) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================
-- CASH REGISTERS
-- ============================================

CREATE TABLE public.cash_registers (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id),
    initial_amount NUMERIC(12, 2) NOT NULL DEFAULT 0,
    closing_amount NUMERIC(12, 2),
    status cash_register_status NOT NULL DEFAULT 'closed',
    opened_at TIMESTAMPTZ,
    closed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================
-- CASH MOVEMENTS
-- ============================================

CREATE TABLE public.cash_movements (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    cash_register_id UUID NOT NULL REFERENCES public.cash_registers(id),
    sale_id UUID REFERENCES public.sales(id),
    type cash_movement_type NOT NULL,
    amount NUMERIC(12, 2) NOT NULL,
    description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================
-- EXPENSES
-- ============================================

CREATE TABLE public.expenses (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id),
    category TEXT NOT NULL,
    amount NUMERIC(12, 2) NOT NULL,
    description TEXT,
    expense_date DATE NOT NULL DEFAULT CURRENT_DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================
-- SETTINGS
-- ============================================

CREATE TABLE public.settings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    key TEXT NOT NULL UNIQUE,
    value JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================
-- REINVESTMENTS
-- ============================================

CREATE TABLE public.reinvestments (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id),
    amount NUMERIC(12, 2) NOT NULL,
    description TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================
-- MONTHLY CLOSURES
-- ============================================

CREATE TABLE public.monthly_closures (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    month INTEGER NOT NULL CHECK (month >= 1 AND month <= 12),
    year INTEGER NOT NULL,
    total_sales NUMERIC(12, 2) NOT NULL DEFAULT 0,
    sales_by_payment_method JSONB NOT NULL DEFAULT '{}',
    expenses_total NUMERIC(12, 2) NOT NULL DEFAULT 0,
    reinvestments_total NUMERIC(12, 2) NOT NULL DEFAULT 0,
    closing_balance NUMERIC(12, 2) NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(month, year)
);

-- ============================================
-- QUOTES
-- ============================================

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

-- ============================================
-- INDEXES
-- ============================================

CREATE INDEX idx_products_category ON public.products(category_id);
CREATE INDEX idx_products_code ON public.products(code);
CREATE INDEX idx_products_stock_low ON public.products(stock) WHERE stock <= min_stock;
CREATE INDEX idx_sales_user ON public.sales(user_id);
CREATE INDEX idx_sales_date ON public.sales(created_at);
CREATE INDEX idx_sale_items_sale ON public.sale_items(sale_id);
CREATE INDEX idx_cash_movements_register ON public.cash_movements(cash_register_id);
CREATE INDEX idx_expenses_user ON public.expenses(user_id);
CREATE INDEX idx_expenses_date ON public.expenses(expense_date);
CREATE INDEX idx_reinvestments_user ON public.reinvestments(user_id);
CREATE INDEX idx_reinvestments_date ON public.reinvestments(created_at);
CREATE INDEX idx_monthly_closures_period ON public.monthly_closures(year, month);
CREATE INDEX idx_quotes_updated_at ON public.quotes(updated_at DESC);
CREATE INDEX idx_quote_items_quote ON public.quote_items(quote_id);

-- ============================================
-- TRIGGERS FOR UPDATED_AT
-- ============================================

CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER profiles_updated_at
    BEFORE UPDATE ON public.profiles
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER categories_updated_at
    BEFORE UPDATE ON public.categories
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER products_updated_at
    BEFORE UPDATE ON public.products
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER sales_updated_at
    BEFORE UPDATE ON public.sales
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER expenses_updated_at
    BEFORE UPDATE ON public.expenses
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER settings_updated_at
    BEFORE UPDATE ON public.settings
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER quotes_updated_at
    BEFORE UPDATE ON public.quotes
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_registers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reinvestments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.monthly_closures ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quotes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quote_items ENABLE ROW LEVEL SECURITY;

-- Profiles: users can read all, admins can update
CREATE POLICY "Profiles are viewable by authenticated users"
    ON public.profiles FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "Admins can update profiles"
    ON public.profiles FOR UPDATE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.profiles
            WHERE id = auth.uid() AND role = 'admin'
        )
    );

-- Categories: all authenticated users can read, admins can write
CREATE POLICY "Categories are viewable by authenticated users"
    ON public.categories FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "Admins can manage categories"
    ON public.categories FOR ALL
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.profiles
            WHERE id = auth.uid() AND role = 'admin'
        )
    );

-- Products: all authenticated users can read, employees can read
CREATE POLICY "Products are viewable by authenticated users"
    ON public.products FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "Admins can manage products"
    ON public.products FOR ALL
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.profiles
            WHERE id = auth.uid() AND role = 'admin'
        )
    );

-- Sales: all authenticated users can read own, admins can read all
CREATE POLICY "Users can view own sales"
    ON public.sales FOR SELECT
    TO authenticated
    USING (user_id = auth.uid() OR EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = auth.uid() AND role = 'admin'
    ));

CREATE POLICY "Employees can create sales"
    ON public.sales FOR INSERT
    TO authenticated
    WITH CHECK (user_id = auth.uid());

CREATE POLICY "Users can update own sales"
    ON public.sales FOR UPDATE
    TO authenticated
    USING (
      user_id = auth.uid() OR EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = auth.uid() AND role = 'admin'
      )
    )
    WITH CHECK (
      user_id = auth.uid() OR EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = auth.uid() AND role = 'admin'
      )
    );

-- Sale items: follows sales access
CREATE POLICY "Sale items are viewable by authenticated users"
    ON public.sale_items FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.sales
            WHERE id = sale_id AND (user_id = auth.uid() OR EXISTS (
                SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'
            ))
        )
    );

CREATE POLICY "Employees can manage sale items"
    ON public.sale_items FOR ALL
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.sales
            WHERE id = sale_id AND user_id = auth.uid()
        )
    );

-- Cash registers: users can access own, admins can access all
CREATE POLICY "Users can manage own cash register"
    ON public.cash_registers FOR ALL
    TO authenticated
    USING (user_id = auth.uid() OR EXISTS (
        SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'
    ));

-- Cash movements: follows cash register access
CREATE POLICY "Users can manage own cash movements"
    ON public.cash_movements FOR ALL
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.cash_registers
            WHERE id = cash_register_id AND (user_id = auth.uid() OR EXISTS (
                SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'
            ))
        )
    );

-- Expenses: all authenticated users can read, employees can create
CREATE POLICY "Expenses are viewable by authenticated users"
    ON public.expenses FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "Employees can manage own expenses"
    ON public.expenses FOR ALL
    TO authenticated
    USING (
        user_id = auth.uid() OR EXISTS (
            SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'
        )
    )
    WITH CHECK (
        user_id = auth.uid() OR EXISTS (
            SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'
        )
    );

-- Settings: admins only
CREATE POLICY "Admins can manage settings"
    ON public.settings FOR ALL
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.profiles
            WHERE id = auth.uid() AND role = 'admin'
        )
    );

-- Reinvestments: all authenticated can read, employees can create
CREATE POLICY "Reinvestments are viewable by authenticated users"
    ON public.reinvestments FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "Employees can manage own reinvestments"
    ON public.reinvestments FOR ALL
    TO authenticated
    USING (
        user_id = auth.uid() OR EXISTS (
            SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'
        )
    )
    WITH CHECK (
        user_id = auth.uid() OR EXISTS (
            SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'
        )
    );

-- Monthly closures: all authenticated can read, admins can create
CREATE POLICY "Monthly closures are viewable by authenticated users"
    ON public.monthly_closures FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "Admins can manage monthly closures"
    ON public.monthly_closures FOR ALL
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.profiles
            WHERE id = auth.uid() AND role = 'admin'
        )
    );

-- Quotes: all authenticated users share and can edit quotes.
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

-- ============================================
-- SEED DATA
-- ============================================

-- Insert default categories
INSERT INTO public.categories (name, description) VALUES
    ('Papelería', 'Artículos de papelería general'),
    ('Tecnología', 'Productos tecnológicos y electrónicos'),
    ('Oficina', 'Muebles y equipos de oficina'),
    ('Otros', 'Productos diversos');

-- Insert default admin profile (after creating auth user)
-- Note: This will be done via Supabase dashboard or migration
-- ============================================
-- HELPER FUNCTIONS
-- ============================================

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

GRANT USAGE, SELECT ON SEQUENCE public.quote_number_seq TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.quotes TO authenticated;
GRANT SELECT, INSERT, DELETE ON public.quote_items TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_quote(UUID, TEXT, TEXT, TEXT, DATE, JSONB)
  TO authenticated;

CREATE OR REPLACE FUNCTION decrement_stock(product_id UUID, quantity INTEGER)
RETURNS void AS $$
BEGIN
  UPDATE products
  SET stock = stock - quantity
  WHERE id = product_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION increment_stock(product_id UUID, quantity INTEGER)
RETURNS void AS $$
BEGIN
  UPDATE products
  SET stock = stock + quantity
  WHERE id = product_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION soft_delete_product(product_id UUID)
RETURNS void AS $$
BEGIN
  UPDATE products
  SET is_active = false
  WHERE id = product_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION reactivate_product(product_id UUID)
RETURNS void AS $$
BEGIN
  UPDATE products
  SET is_active = true
  WHERE id = product_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION hard_delete_product(p_id UUID)
RETURNS void AS $$
BEGIN
  DELETE FROM sale_items WHERE product_id = p_id;
  DELETE FROM products WHERE id = p_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION calculate_available_balance()
RETURNS NUMERIC(12, 2) AS $$
DECLARE
  total_sales NUMERIC(12, 2);
  total_reinvestments NUMERIC(12, 2);
BEGIN
  SELECT COALESCE(SUM(total), 0) INTO total_sales
  FROM sales
  WHERE status = 'completed';

  SELECT COALESCE(SUM(amount), 0) INTO total_reinvestments
  FROM reinvestments;

  RETURN total_sales - total_reinvestments;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION create_monthly_closure(
  p_month INTEGER,
  p_year INTEGER
)
RETURNS void AS $$
DECLARE
  month_start DATE;
  month_end DATE;
  total_sales NUMERIC(12, 2);
  expenses_total NUMERIC(12, 2);
  reinvestments_total NUMERIC(12, 2);
  closing_balance NUMERIC(12, 2);
  sales_by_method JSONB;
BEGIN
  month_start := make_date(p_year, p_month, 1);
  month_end := make_date(p_year, p_month, 1) + INTERVAL '1 month' - INTERVAL '1 day';

  SELECT COALESCE(SUM(total), 0) INTO total_sales
  FROM sales
  WHERE status = 'completed'
    AND created_at >= month_start
    AND created_at < month_start + INTERVAL '1 month';

  SELECT jsonb_object_agg(payment_method, sum_total)
  INTO sales_by_method
  FROM (
    SELECT payment_method, SUM(total) as sum_total
    FROM sales
    WHERE status = 'completed'
      AND created_at >= month_start
      AND created_at < month_start + INTERVAL '1 month'
    GROUP BY payment_method
  ) sub;

  SELECT COALESCE(SUM(amount), 0) INTO expenses_total
  FROM expenses
  WHERE expense_date >= month_start AND expense_date <= month_end;

  SELECT COALESCE(SUM(amount), 0) INTO reinvestments_total
  FROM reinvestments
  WHERE created_at >= month_start AND created_at < month_start + INTERVAL '1 month';

  closing_balance := total_sales - expenses_total - reinvestments_total;

  INSERT INTO monthly_closures (
    month, year, total_sales, sales_by_payment_method,
    expenses_total, reinvestments_total, closing_balance
  )
  VALUES (p_month, p_year, total_sales, COALESCE(sales_by_method, '{}'::jsonb),
          expenses_total, reinvestments_total, closing_balance)
  ON CONFLICT (month, year) DO UPDATE
    SET total_sales = EXCLUDED.total_sales,
        sales_by_payment_method = EXCLUDED.sales_by_payment_method,
        expenses_total = EXCLUDED.expenses_total,
        reinvestments_total = EXCLUDED.reinvestments_total,
        closing_balance = EXCLUDED.closing_balance,
        created_at = NOW();
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- COMPLETE SALES AGGREGATES (not limited by PostgREST max rows)
-- ============================================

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
