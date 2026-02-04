# Personal Expense Tracking Application - Design Document

## Executive Summary

A full-stack expense tracking application that enables users to monitor spending, set budgets by category, and compare monthly expenses with intelligent insights.

---

## Technology Stack

### Backend
- **Ruby on Rails 7.x** - API-only mode
- **PostgreSQL** - Primary database
- **Redis** - Caching and background jobs
- **Sidekiq** - Background job processing

### Frontend
- **React 18+** - UI framework
- **TypeScript** - Type safety
- **Redux Toolkit** - State management
- **React Query** - Server state management
- **Chart.js / Recharts** - Data visualization
- **Tailwind CSS** - Styling

### DevOps & Tools
- **Docker** - Containerization
- **RSpec** - Rails testing
- **Jest + React Testing Library** - Frontend testing
- **GitHub Actions** - CI/CD

---

## Architecture Overview

### High-Level Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                        React Frontend                        │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌─────────────┐│
│  │Dashboard │  │ Expenses │  │ Budgets  │  │  Analytics  ││
│  └──────────┘  └──────────┘  └──────────┘  └─────────────┘│
└────────────────────────┬────────────────────────────────────┘
                         │ REST API / JSON
┌────────────────────────▼────────────────────────────────────┐
│                   Rails API Backend                          │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────────┐ │
│  │ Controllers  │  │   Services   │  │   Repositories   │ │
│  └──────────────┘  └──────────────┘  └──────────────────┘ │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────────┐ │
│  │   Models     │  │  Decorators  │  │    Observers     │ │
│  └──────────────┘  └──────────────┘  └──────────────────┘ │
└────────────────────────┬────────────────────────────────────┘
                         │
┌────────────────────────▼────────────────────────────────────┐
│              PostgreSQL + Redis                              │
└──────────────────────────────────────────────────────────────┘
```

---

## Database Schema Design

### Core Tables

```sql
-- Users
CREATE TABLE users (
  id BIGSERIAL PRIMARY KEY,
  email VARCHAR(255) UNIQUE NOT NULL,
  encrypted_password VARCHAR(255) NOT NULL,
  first_name VARCHAR(100),
  last_name VARCHAR(100),
  currency VARCHAR(3) DEFAULT 'USD',
  created_at TIMESTAMP NOT NULL,
  updated_at TIMESTAMP NOT NULL
);

-- Categories
CREATE TABLE categories (
  id BIGSERIAL PRIMARY KEY,
  user_id BIGINT REFERENCES users(id) ON DELETE CASCADE,
  name VARCHAR(100) NOT NULL,
  color VARCHAR(7), -- Hex color code
  icon VARCHAR(50),
  is_system BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMP NOT NULL,
  updated_at TIMESTAMP NOT NULL,
  UNIQUE(user_id, name)
);

-- Budgets
CREATE TABLE budgets (
  id BIGSERIAL PRIMARY KEY,
  user_id BIGINT REFERENCES users(id) ON DELETE CASCADE,
  category_id BIGINT REFERENCES categories(id) ON DELETE CASCADE,
  amount DECIMAL(12, 2) NOT NULL,
  period_type VARCHAR(20) NOT NULL, -- 'monthly' or 'annual'
  start_date DATE NOT NULL,
  end_date DATE,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP NOT NULL,
  updated_at TIMESTAMP NOT NULL,
  INDEX idx_budgets_user_period (user_id, start_date, end_date)
);

-- Expenses
CREATE TABLE expenses (
  id BIGSERIAL PRIMARY KEY,
  user_id BIGINT REFERENCES users(id) ON DELETE CASCADE,
  category_id BIGINT REFERENCES categories(id) ON DELETE SET NULL,
  amount DECIMAL(12, 2) NOT NULL,
  description TEXT,
  expense_date DATE NOT NULL,
  payment_method VARCHAR(50),
  notes TEXT,
  created_at TIMESTAMP NOT NULL,
  updated_at TIMESTAMP NOT NULL,
  INDEX idx_expenses_user_date (user_id, expense_date),
  INDEX idx_expenses_category (category_id)
);

-- Monthly Summaries (Materialized for performance)
CREATE TABLE monthly_summaries (
  id BIGSERIAL PRIMARY KEY,
  user_id BIGINT REFERENCES users(id) ON DELETE CASCADE,
  category_id BIGINT REFERENCES categories(id) ON DELETE CASCADE,
  year INTEGER NOT NULL,
  month INTEGER NOT NULL,
  total_amount DECIMAL(12, 2) NOT NULL,
  expense_count INTEGER NOT NULL,
  budget_amount DECIMAL(12, 2),
  created_at TIMESTAMP NOT NULL,
  updated_at TIMESTAMP NOT NULL,
  UNIQUE(user_id, category_id, year, month)
);
```

---

## Object-Oriented Design Patterns

### 1. **Service Object Pattern** (Primary Pattern)

Encapsulate business logic in dedicated service classes. This keeps controllers thin and models focused on data.

**Example: ExpenseCreationService**

```ruby
# app/services/expense_creation_service.rb
class ExpenseCreationService
  def initialize(user, expense_params)
    @user = user
    @expense_params = expense_params
  end

  def call
    ActiveRecord::Base.transaction do
      expense = create_expense
      update_monthly_summary(expense)
      notify_budget_threshold(expense) if budget_exceeded?(expense)
      expense
    end
  rescue ActiveRecord::RecordInvalid => e
    OpenStruct.new(success?: false, errors: e.record.errors)
  end

  private

  def create_expense
    @user.expenses.create!(@expense_params)
  end

  def update_monthly_summary(expense)
    MonthlySummaryUpdater.new(expense).update
  end

  def budget_exceeded?(expense)
    BudgetChecker.new(@user, expense).exceeded?
  end

  def notify_budget_threshold(expense)
    BudgetNotificationService.new(@user, expense).notify
  end
end
```

### 2. **Repository Pattern**

Encapsulate data access logic and provide a clean interface for querying.

**Example: ExpenseRepository**

```ruby
# app/repositories/expense_repository.rb
class ExpenseRepository
  def initialize(user)
    @user = user
  end

  def find_by_month(year, month)
    @user.expenses
      .where('EXTRACT(YEAR FROM expense_date) = ?', year)
      .where('EXTRACT(MONTH FROM expense_date) = ?', month)
      .includes(:category)
      .order(expense_date: :desc)
  end

  def total_by_category(start_date, end_date)
    @user.expenses
      .where(expense_date: start_date..end_date)
      .group(:category_id)
      .sum(:amount)
  end

  def monthly_totals(year)
    @user.expenses
      .where('EXTRACT(YEAR FROM expense_date) = ?', year)
      .group("EXTRACT(MONTH FROM expense_date)")
      .sum(:amount)
  end
end
```

### 3. **Decorator Pattern**

Add presentation logic without modifying the core models.

**Example: ExpenseDecorator**

```ruby
# app/decorators/expense_decorator.rb
class ExpenseDecorator < SimpleDelegator
  def formatted_amount
    ActionController::Base.helpers.number_to_currency(amount)
  end

  def formatted_date
    expense_date.strftime('%B %d, %Y')
  end

  def category_name
    category&.name || 'Uncategorized'
  end

  def category_color
    category&.color || '#cccccc'
  end

  def status_badge
    return 'on-budget' if within_budget?
    'over-budget'
  end

  private

  def within_budget?
    # Logic to check if expense is within category budget
    budget = Budget.active.find_by(
      user_id: user_id,
      category_id: category_id
    )
    return true unless budget
    
    month_total = ExpenseRepository.new(user).find_by_month(
      expense_date.year,
      expense_date.month
    ).sum(:amount)
    
    month_total <= budget.amount
  end
end
```

### 4. **Strategy Pattern**

Different algorithms for budget calculations based on period type.

**Example: Budget Calculators**

```ruby
# app/strategies/budget_calculator_strategy.rb
class BudgetCalculatorStrategy
  def self.for(budget)
    case budget.period_type
    when 'monthly'
      MonthlyBudgetCalculator.new(budget)
    when 'annual'
      AnnualBudgetCalculator.new(budget)
    else
      raise "Unknown budget period: #{budget.period_type}"
    end
  end
end

class MonthlyBudgetCalculator
  def initialize(budget)
    @budget = budget
  end

  def remaining_amount(current_date = Date.today)
    @budget.amount - spent_amount(current_date)
  end

  def spent_amount(current_date)
    year = current_date.year
    month = current_date.month
    
    Expense.where(
      user_id: @budget.user_id,
      category_id: @budget.category_id
    ).where(
      'EXTRACT(YEAR FROM expense_date) = ? AND EXTRACT(MONTH FROM expense_date) = ?',
      year, month
    ).sum(:amount)
  end

  def percentage_used(current_date = Date.today)
    (spent_amount(current_date) / @budget.amount * 100).round(2)
  end
end

class AnnualBudgetCalculator
  def initialize(budget)
    @budget = budget
  end

  def remaining_amount(current_date = Date.today)
    @budget.amount - spent_amount(current_date)
  end

  def spent_amount(current_date)
    year = current_date.year
    
    Expense.where(
      user_id: @budget.user_id,
      category_id: @budget.category_id
    ).where(
      'EXTRACT(YEAR FROM expense_date) = ?', year
    ).sum(:amount)
  end

  def percentage_used(current_date = Date.today)
    (spent_amount(current_date) / @budget.amount * 100).round(2)
  end
end
```

### 5. **Observer Pattern**

Monitor expense changes and trigger actions.

**Example: ExpenseObserver**

```ruby
# app/observers/expense_observer.rb
class ExpenseObserver < ActiveRecord::Observer
  def after_create(expense)
    update_summary(expense)
    check_budget_alerts(expense)
  end

  def after_update(expense)
    update_summary(expense) if expense.saved_change_to_amount?
  end

  def after_destroy(expense)
    update_summary(expense)
  end

  private

  def update_summary(expense)
    MonthlySummaryUpdaterJob.perform_later(
      expense.user_id,
      expense.expense_date.year,
      expense.expense_date.month
    )
  end

  def check_budget_alerts(expense)
    BudgetAlertCheckerJob.perform_later(expense.id)
  end
end
```

### 6. **Factory Pattern**

Create complex objects with various configurations.

**Example: ReportFactory**

```ruby
# app/factories/report_factory.rb
class ReportFactory
  def self.create(type, user, params = {})
    case type
    when :monthly_comparison
      MonthlyComparisonReport.new(user, params)
    when :category_breakdown
      CategoryBreakdownReport.new(user, params)
    when :budget_performance
      BudgetPerformanceReport.new(user, params)
    when :yearly_summary
      YearlySummaryReport.new(user, params)
    else
      raise "Unknown report type: #{type}"
    end
  end
end

# Usage in controller:
# report = ReportFactory.create(:monthly_comparison, current_user, 
#   current_month: Date.today, previous_month: 1.month.ago)
```

### 7. **Command Pattern**

Encapsulate operations for undo/redo or queuing.

**Example: BudgetCommands**

```ruby
# app/commands/budget_command.rb
class BudgetCommand
  def initialize(budget, params)
    @budget = budget
    @params = params
    @previous_state = nil
  end

  def execute
    raise NotImplementedError
  end

  def undo
    raise NotImplementedError
  end
end

class UpdateBudgetCommand < BudgetCommand
  def execute
    @previous_state = @budget.attributes.slice('amount', 'start_date', 'end_date')
    @budget.update!(@params)
    @budget
  end

  def undo
    @budget.update!(@previous_state) if @previous_state
  end
end
```

---

## Core Models

### User Model

```ruby
# app/models/user.rb
class User < ApplicationRecord
  has_many :expenses, dependent: :destroy
  has_many :budgets, dependent: :destroy
  has_many :categories, dependent: :destroy
  has_many :monthly_summaries, dependent: :destroy

  validates :email, presence: true, uniqueness: true
  validates :currency, inclusion: { in: %w[USD EUR GBP JPY] }

  after_create :create_default_categories

  private

  def create_default_categories
    DefaultCategoryCreator.new(self).create
  end
end
```

### Expense Model

```ruby
# app/models/expense.rb
class Expense < ApplicationRecord
  belongs_to :user
  belongs_to :category, optional: true

  validates :amount, presence: true, numericality: { greater_than: 0 }
  validates :expense_date, presence: true

  scope :for_month, ->(year, month) {
    where('EXTRACT(YEAR FROM expense_date) = ?', year)
      .where('EXTRACT(MONTH FROM expense_date) = ?', month)
  }

  scope :for_category, ->(category_id) { where(category_id: category_id) }
  scope :recent, -> { order(expense_date: :desc, created_at: :desc) }
end
```

### Budget Model

```ruby
# app/models/budget.rb
class Budget < ApplicationRecord
  belongs_to :user
  belongs_to :category

  validates :amount, presence: true, numericality: { greater_than: 0 }
  validates :period_type, inclusion: { in: %w[monthly annual] }
  validates :start_date, presence: true

  scope :active, -> { where(is_active: true) }
  scope :for_period, ->(period_type) { where(period_type: period_type) }

  def calculator
    @calculator ||= BudgetCalculatorStrategy.for(self)
  end

  def spent_amount(date = Date.today)
    calculator.spent_amount(date)
  end

  def remaining_amount(date = Date.today)
    calculator.remaining_amount(date)
  end

  def percentage_used(date = Date.today)
    calculator.percentage_used(date)
  end

  def over_budget?(date = Date.today)
    spent_amount(date) > amount
  end
end
```

---

## API Design

### RESTful Endpoints

```
# Authentication
POST   /api/v1/auth/register
POST   /api/v1/auth/login
DELETE /api/v1/auth/logout

# Expenses
GET    /api/v1/expenses
POST   /api/v1/expenses
GET    /api/v1/expenses/:id
PATCH  /api/v1/expenses/:id
DELETE /api/v1/expenses/:id
GET    /api/v1/expenses/monthly/:year/:month

# Budgets
GET    /api/v1/budgets
POST   /api/v1/budgets
GET    /api/v1/budgets/:id
PATCH  /api/v1/budgets/:id
DELETE /api/v1/budgets/:id
GET    /api/v1/budgets/active

# Categories
GET    /api/v1/categories
POST   /api/v1/categories
PATCH  /api/v1/categories/:id
DELETE /api/v1/categories/:id

# Analytics & Reports
GET    /api/v1/analytics/monthly-comparison
GET    /api/v1/analytics/category-breakdown
GET    /api/v1/analytics/budget-performance
GET    /api/v1/analytics/trends
```

### Example API Response

**Monthly Comparison Endpoint**

```json
{
  "current_month": {
    "year": 2026,
    "month": 2,
    "total": 2450.00,
    "by_category": [
      {
        "category_id": 1,
        "category_name": "Insurance",
        "amount": 500.00,
        "budget": 600.00,
        "status": "within_budget",
        "percentage_used": 83.33
      },
      {
        "category_id": 2,
        "category_name": "School Fee",
        "amount": 800.00,
        "budget": 750.00,
        "status": "over_budget",
        "percentage_used": 106.67
      }
    ]
  },
  "previous_month": {
    "year": 2026,
    "month": 1,
    "total": 2100.00,
    "by_category": [
      {
        "category_id": 1,
        "category_name": "Insurance",
        "amount": 500.00
      }
    ]
  },
  "comparison": {
    "difference": 350.00,
    "percentage_change": 16.67,
    "trend": "increased"
  }
}
```

---

## Key Features Implementation

### 1. Monthly Comparison Service

```ruby
# app/services/monthly_comparison_service.rb
class MonthlyComparisonService
  def initialize(user, current_month, previous_month)
    @user = user
    @current_month = current_month
    @previous_month = previous_month
  end

  def call
    {
      current_month: month_data(@current_month),
      previous_month: month_data(@previous_month),
      comparison: comparison_data
    }
  end

  private

  def month_data(date)
    repository = ExpenseRepository.new(@user)
    expenses = repository.find_by_month(date.year, date.month)
    
    {
      year: date.year,
      month: date.month,
      total: expenses.sum(:amount),
      by_category: category_breakdown(expenses, date)
    }
  end

  def category_breakdown(expenses, date)
    expenses.group_by(&:category_id).map do |category_id, category_expenses|
      category = Category.find(category_id)
      budget = find_budget(category_id, date)
      
      amount = category_expenses.sum(&:amount)
      
      {
        category_id: category_id,
        category_name: category.name,
        amount: amount,
        budget: budget&.amount,
        status: budget_status(amount, budget),
        percentage_used: budget ? (amount / budget.amount * 100).round(2) : nil
      }
    end
  end

  def find_budget(category_id, date)
    Budget.active.find_by(
      user_id: @user.id,
      category_id: category_id,
      period_type: 'monthly'
    )
  end

  def budget_status(amount, budget)
    return nil unless budget
    amount <= budget.amount ? 'within_budget' : 'over_budget'
  end

  def comparison_data
    current = month_data(@current_month)[:total]
    previous = month_data(@previous_month)[:total]
    
    difference = current - previous
    percentage = previous > 0 ? ((difference / previous) * 100).round(2) : 0
    
    {
      difference: difference,
      percentage_change: percentage,
      trend: difference > 0 ? 'increased' : 'decreased'
    }
  end
end
```

### 2. Budget Alert System

```ruby
# app/services/budget_alert_service.rb
class BudgetAlertService
  ALERT_THRESHOLDS = [0.75, 0.90, 1.0].freeze

  def initialize(user)
    @user = user
  end

  def check_all_budgets
    active_budgets.each do |budget|
      check_budget(budget)
    end
  end

  private

  def active_budgets
    @user.budgets.active
  end

  def check_budget(budget)
    percentage = budget.percentage_used
    
    ALERT_THRESHOLDS.each do |threshold|
      if percentage >= threshold * 100 && !alert_sent?(budget, threshold)
        send_alert(budget, threshold)
        mark_alert_sent(budget, threshold)
      end
    end
  end

  def send_alert(budget, threshold)
    # Email, push notification, or in-app notification
    BudgetAlertMailer.threshold_reached(
      @user, 
      budget, 
      (threshold * 100).to_i
    ).deliver_later
  end

  def alert_sent?(budget, threshold)
    # Check if alert was already sent for this threshold
    Rails.cache.exist?(alert_cache_key(budget, threshold))
  end

  def mark_alert_sent(budget, threshold)
    Rails.cache.write(
      alert_cache_key(budget, threshold), 
      true, 
      expires_in: budget_period_duration(budget)
    )
  end

  def alert_cache_key(budget, threshold)
    "budget_alert:#{budget.id}:#{threshold}:#{current_period(budget)}"
  end

  def current_period(budget)
    case budget.period_type
    when 'monthly'
      Date.today.strftime('%Y-%m')
    when 'annual'
      Date.today.year
    end
  end

  def budget_period_duration(budget)
    budget.period_type == 'monthly' ? 1.month : 1.year
  end
end
```

---

## Performance Optimizations

### 1. Database Indexing Strategy

```ruby
# db/migrate/xxx_add_performance_indexes.rb
class AddPerformanceIndexes < ActiveRecord::Migration[7.0]
  def change
    # Composite index for common query patterns
    add_index :expenses, [:user_id, :expense_date, :category_id], 
      name: 'idx_expenses_user_date_category'
    
    # Partial index for active budgets
    add_index :budgets, [:user_id, :category_id], 
      where: "is_active = true",
      name: 'idx_active_budgets'
    
    # Index for monthly summary lookups
    add_index :monthly_summaries, [:user_id, :year, :month],
      name: 'idx_monthly_summaries_lookup'
  end
end
```

### 2. Caching Strategy

```ruby
# app/models/user.rb
class User < ApplicationRecord
  def monthly_summary(year, month)
    Rails.cache.fetch(
      "user:#{id}:monthly_summary:#{year}:#{month}",
      expires_in: 1.hour
    ) do
      calculate_monthly_summary(year, month)
    end
  end

  private

  def calculate_monthly_summary(year, month)
    ExpenseRepository.new(self).find_by_month(year, month)
      .group(:category_id)
      .sum(:amount)
  end
end
```

### 3. Background Jobs

```ruby
# app/jobs/monthly_summary_updater_job.rb
class MonthlySummaryUpdaterJob < ApplicationJob
  queue_as :default

  def perform(user_id, year, month)
    user = User.find(user_id)
    updater = MonthlySummaryUpdater.new(user, year, month)
    updater.update_or_create
    
    # Invalidate cache
    Rails.cache.delete("user:#{user_id}:monthly_summary:#{year}:#{month}")
  end
end
```

---

## Testing Strategy

### RSpec Examples

```ruby
# spec/services/monthly_comparison_service_spec.rb
RSpec.describe MonthlyComparisonService do
  let(:user) { create(:user) }
  let(:category) { create(:category, user: user) }
  let(:current_month) { Date.new(2026, 2, 1) }
  let(:previous_month) { Date.new(2026, 1, 1) }

  before do
    create(:budget, user: user, category: category, amount: 1000)
    create(:expense, user: user, category: category, amount: 800, 
      expense_date: current_month)
    create(:expense, user: user, category: category, amount: 600, 
      expense_date: previous_month)
  end

  subject { described_class.new(user, current_month, previous_month) }

  describe '#call' do
    it 'returns comparison data' do
      result = subject.call
      
      expect(result[:current_month][:total]).to eq(800)
      expect(result[:previous_month][:total]).to eq(600)
      expect(result[:comparison][:trend]).to eq('increased')
    end

    it 'includes budget status' do
      result = subject.call
      category_data = result[:current_month][:by_category].first
      
      expect(category_data[:status]).to eq('within_budget')
      expect(category_data[:percentage_used]).to eq(80.0)
    end
  end
end
```

---

## Security Considerations

1. **Authentication**: Use JWT tokens or Rails session-based auth
2. **Authorization**: Implement policy objects (Pundit gem)
3. **Input Validation**: Strong parameters, model validations
4. **SQL Injection Prevention**: Use ActiveRecord parameterized queries
5. **XSS Protection**: React's built-in escaping + CSP headers
6. **CSRF Protection**: Rails built-in CSRF tokens
7. **Rate Limiting**: Use Rack::Attack for API endpoints

---

## Deployment Considerations

### Docker Compose Setup

```yaml
version: '3.8'

services:
  db:
    image: postgres:15
    environment:
      POSTGRES_PASSWORD: password
    volumes:
      - postgres_data:/var/lib/postgresql/data

  redis:
    image: redis:7-alpine

  backend:
    build: ./backend
    command: bundle exec rails server -b 0.0.0.0
    volumes:
      - ./backend:/app
    ports:
      - "3000:3000"
    depends_on:
      - db
      - redis

  frontend:
    build: ./frontend
    command: npm start
    volumes:
      - ./frontend:/app
    ports:
      - "3001:3001"
    depends_on:
      - backend

  sidekiq:
    build: ./backend
    command: bundle exec sidekiq
    depends_on:
      - db
      - redis

volumes:
  postgres_data:
```

---

## Running the App Locally

### Prerequisites

- **Ruby 3.2+** - Check with `ruby --version`
- **PostgreSQL 15+** - Check with `psql --version`
- **Redis 7+** - Check with `redis-cli --version`
- **Node.js 18+** (for frontend) - Check with `node --version`
- **Bundler** - Check with `bundle --version`

### Backend Setup

1. **Clone and navigate to the project**
   ```bash
   cd /expense-tracker-api
   ```

2. **Install dependencies**
   ```bash
   bundle install
   ```

3. **Setup environment variables** (if needed)
   ```bash
   # Copy credentials or create .env file for development
   # The app uses Rails encrypted credentials
   ```

4. **Create and migrate the database**
   ```bash
   rails db:create
   rails db:migrate
   ```

5. **Seed the database** (optional - for test data)
   ```bash
   rails db:seed
   ```

6. **Start Redis** (in a separate terminal)
   ```bash
   redis-server
   ```

7. **Start the Rails server**
   ```bash
   rails server
   # or
   rails s
   ```
   The API will be available at `http://localhost:3000`

8. **Start Sidekiq** (for background jobs, in another terminal)
   ```bash
   bundle exec sidekiq
   ```

### Running Tests

Run the full test suite:
```bash
bundle exec rspec
```

Run tests for a specific file:
```bash
bundle exec rspec spec/services/monthly_comparison_service_spec.rb
```

Run tests with specific patterns:
```bash
bundle exec rspec spec/services/csv_import_service_spec.rb -e "creates import record"
```

Run tests with coverage:
```bash
COVERAGE=true bundle exec rspec
```

### Using Docker

Build and run the application with Docker Compose:

```bash
docker-compose up
```

This will start:
- PostgreSQL database on port 5432
- Redis cache on port 6379
- Rails API on port 3000
- Sidekiq worker for background jobs

To run migrations in Docker:
```bash
docker-compose exec backend rails db:create db:migrate
```

### Frontend Integration

If running the React frontend locally:

```bash
# In a separate terminal/directory
cd frontend
npm install
npm start
```

The frontend will run on `http://localhost:3001` and proxy API requests to `http://localhost:3000`

### Troubleshooting

**Port Already in Use**
```bash
# Find process using port 3000
lsof -i :3000

# Kill the process
kill -9 <PID>
```

**Database Connection Issues**
```bash
# Check PostgreSQL is running
psql -U postgres -l

# Reset the database
rails db:drop db:create db:migrate
```

**Redis Connection Issues**
```bash
# Check Redis is running
redis-cli ping
# Should respond with PONG
```

---

## Summary of Design Patterns Used

| Pattern | Purpose | Implementation |
|---------|---------|----------------|
| **Service Object** | Encapsulate business logic | ExpenseCreationService, MonthlyComparisonService |
| **Repository** | Abstract data access | ExpenseRepository, BudgetRepository |
| **Decorator** | Add presentation logic | ExpenseDecorator, BudgetDecorator |
| **Strategy** | Different algorithms for budgets | MonthlyBudgetCalculator, AnnualBudgetCalculator |
| **Observer** | React to model changes | ExpenseObserver for cache invalidation |
| **Factory** | Create complex objects | ReportFactory for different report types |
| **Command** | Encapsulate operations | UpdateBudgetCommand with undo support |

---
