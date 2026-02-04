module Services
  class ExpenseCreationService
    include ActiveModel::Model
    
    attr_reader :expense, :errors
    
    def initialize(user, expense_params)
      @user = user
      @expense_params = expense_params
      @errors = []
    end
    
    def call
      ActiveRecord::Base.transaction do
        create_expense
        update_monthly_summary if @expense.persisted?
        check_budget_alerts if @expense.persisted?
        
        return success_result if @expense.persisted?
        error_result
      end
    rescue StandardError => e
      @errors << e.message
      error_result
    end
    
    private
    
    def create_expense
      @expense = @user.expenses.build(@expense_params)
      @expense.save
    end
    
    def update_monthly_summary
      MonthlySummaryUpdaterJob.perform_later(
        @user.id,
        @expense.expense_date.year,
        @expense.expense_date.month,
        @expense.category_id
      )
    end
    
    def check_budget_alerts
      budget = find_active_budget
      return unless budget
      
      calculator = BudgetCalculatorStrategy.for(budget)
      percentage = calculator.percentage_used(@expense.expense_date)
      
      if percentage >= 90
        BudgetAlertJob.perform_later(@user.id, budget.id, percentage)
      end
    end
    
    def find_active_budget
      Budget.active.find_by(
        user_id: @user.id,
        category_id: @expense.category_id,
        period_type: 'monthly'
      )
    end
    
    def success_result
      OpenStruct.new(
        success?: true,
        expense: @expense,
        errors: []
      )
    end
    
    def error_result
      @errors += @expense.errors.full_messages if @expense
      OpenStruct.new(
        success?: false,
        expense: @expense,
        errors: @errors
      )
    end
  end
end
