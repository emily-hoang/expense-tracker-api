module Services
  class MonthlyComparisonService
    def initialize(user, current_month: Date.today, previous_month: 1.month.ago)
      @user = user
      @current_month = current_month.beginning_of_month
      @previous_month = previous_month.beginning_of_month
    end
    
    def call
      {
        current_month: month_summary(@current_month),
        previous_month: month_summary(@previous_month),
        comparison: calculate_comparison,
        budget_summary: budget_performance
      }
    end
    
    private
    
    def month_summary(date)
      expenses = fetch_expenses(date)
      
      {
        year: date.year,
        month: date.month,
        month_name: date.strftime('%B'),
        total: expenses.sum(&:amount),
        count: expenses.count,
        by_category: group_by_category(expenses, date),
        daily_breakdown: daily_breakdown(expenses)
      }
    end
    
    def fetch_expenses(date)
      @user.expenses
        .where(expense_date: date.beginning_of_month..date.end_of_month)
        .includes(:category)
        .to_a
    end
    
    def group_by_category(expenses, date)
      expenses.group_by(&:category).map do |category, cat_expenses|
        amount = cat_expenses.sum(&:amount)
        budget = find_budget(category, date)
        
        {
          category_id: category&.id,
          category_name: category&.name || 'Uncategorized',
          category_color: category&.color,
          amount: amount,
          count: cat_expenses.count,
          budget: budget&.amount,
          budget_status: determine_status(amount, budget),
          percentage_used: calculate_percentage(amount, budget)
        }
      end.sort_by { |c| -c[:amount] }
    end
    
    def daily_breakdown(expenses)
      expenses.group_by { |e| e.expense_date.day }.map do |day, day_expenses|
        {
          day: day,
          total: day_expenses.sum(&:amount),
          count: day_expenses.count
        }
      end.sort_by { |d| d[:day] }
    end
    
    def find_budget(category, date)
      return nil unless category
      
      Budget.active.find_by(
        user_id: @user.id,
        category_id: category.id,
        period_type: 'monthly'
      )
    end
    
    def determine_status(amount, budget)
      return nil unless budget
      
      percentage = (amount / budget.amount * 100).round(2)
      
      case percentage
      when 0...75 then 'on_track'
      when 75...90 then 'warning'
      when 90...100 then 'near_limit'
      else 'over_budget'
      end
    end
    
    def calculate_percentage(amount, budget)
      return nil unless budget && budget.amount > 0
      (amount / budget.amount * 100).round(2)
    end
    
    def calculate_comparison
      current_total = month_summary(@current_month)[:total]
      previous_total = month_summary(@previous_month)[:total]
      
      difference = current_total - previous_total
      percentage_change = previous_total > 0 ? 
        ((difference / previous_total) * 100).round(2) : 0
      
      {
        difference: difference,
        percentage_change: percentage_change,
        trend: determine_trend(difference),
        message: comparison_message(difference, percentage_change)
      }
    end
    
    def determine_trend(difference)
      return 'stable' if difference.abs < 10
      difference > 0 ? 'increased' : 'decreased'
    end
    
    def comparison_message(difference, percentage)
      if difference > 0
        "Spending increased by #{percentage.abs}%"
      elsif difference < 0
        "Spending decreased by #{percentage.abs}%"
      else
        "Spending remained stable"
      end
    end
    
    def budget_performance
      budgets = Budget.active.where(user_id: @user.id, period_type: 'monthly')
      
      {
        total_budgets: budgets.count,
        total_budget_amount: budgets.sum(:amount),
        budgets_exceeded: count_exceeded_budgets(budgets),
        overall_status: overall_budget_status(budgets)
      }
    end
    
    def count_exceeded_budgets(budgets)
      budgets.count do |budget|
        calculator = BudgetCalculatorStrategy.for(budget)
        calculator.percentage_used(@current_month) > 100
      end
    end
    
    def overall_budget_status(budgets)
      exceeded = count_exceeded_budgets(budgets)
      total = budgets.count
      
      return 'no_budgets' if total.zero?
      return 'over_budget' if exceeded > total / 2
      return 'warning' if exceeded > 0
      'on_track'
    end
  end
end
