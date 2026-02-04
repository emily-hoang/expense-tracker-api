module Services
  class CsvImportService
    attr_reader :import_record, :errors
    
    def initialize(user, file_path, options = {})
      @user = user
      @file_path = file_path
      @options = options
      @errors = []
      @import_record = nil
    end
    
    def call
      create_import_record
      
      # Parse CSV
      parser = CsvParserService.new(@file_path)
      result = parser.parse
      
      unless result[:success]
        fail_import(result[:errors])
        return import_result
      end
      
      # Update total rows
      @import_record.update(total_rows: result[:total_count])
      
      # Process transactions
      process_transactions(result[:rows])
      
      # Update status
      finalize_import
      
      import_result
    rescue StandardError => e
      fail_import([e.message])
      import_result
    end
    
    private
    
    def create_import_record
      @import_record = @user.import_records.create!(
        filename: File.basename(@file_path),
        status: 'processing',
        started_at: Time.current,
        import_summary: {}
      )
    end
    
    def process_transactions(rows)
      categorizer = TransactionCategorizer.new(@user)
      imported = 0
      skipped = 0
      failed = 0
      
      rows.each do |row|
        # Skip income transactions unless explicitly requested
        if row[:transaction_type] == 'income' && !@options[:import_income]
          skipped += 1
          next
        end
        
        # Check for duplicates
        if duplicate_exists?(row)
          skipped += 1
          next
        end
        
        # Create expense
        if create_expense(row, categorizer)
          imported += 1
        else
          failed += 1
        end
      end
      
      @import_record.update(
        imported_count: imported,
        skipped_count: skipped,
        failed_count: failed
      )
    end
    
    def duplicate_exists?(row)
      @user.expenses.exists?(
        expense_date: row[:date],
        amount: row[:amount].abs,
        original_description: row[:description]
      )
    end
    
    def create_expense(row, categorizer)
      # Auto-categorize
      category = categorizer.categorize(row[:merchant], row[:description])
      
      expense = @user.expenses.build(
        amount: row[:amount].abs,
        description: row[:merchant] || row[:description].truncate(100),
        original_description: row[:description],
        merchant_name: row[:merchant],
        transaction_type: row[:transaction_type],
        expense_date: row[:date],
        category: category,
        import_record: @import_record
      )
      
      if expense.save
        # Learn from this import for future categorization
        categorizer.learn_from_expense(expense) if category
        true
      else
        @errors << "Row #{row}: #{expense.errors.full_messages.join(', ')}"
        false
      end
    end
    
    def finalize_import
      status = if @import_record.failed_count.zero?
                 'completed'
               elsif @import_record.imported_count.zero?
                 'failed'
               else
                 'partial'
               end
      
      @import_record.update(
        status: status,
        completed_at: Time.current,
        error_messages: @errors,
        import_summary: generate_summary
      )
    end
    
    def fail_import(errors)
      @errors += errors
      @import_record&.update(
        status: 'failed',
        completed_at: Time.current,
        error_messages: @errors
      )
    end
    
    def generate_summary
      {
        total_amount: calculate_total_amount,
        date_range: calculate_date_range,
        categories_used: count_categories,
        merchants: list_merchants
      }
    end
    
    def calculate_total_amount
      @import_record.expenses.sum(:amount)
    end
    
    def calculate_date_range
      expenses = @import_record.expenses
      return {} if expenses.empty?
      
      {
        start_date: expenses.minimum(:expense_date),
        end_date: expenses.maximum(:expense_date)
      }
    end
    
    def count_categories
      @import_record.expenses.where.not(category_id: nil).distinct.count(:category_id)
    end
    
    def list_merchants
      @import_record.expenses.where.not(merchant_name: nil)
                    .distinct.pluck(:merchant_name).sort
    end
    
    def import_result
      OpenStruct.new(
        success: @import_record&.status != 'failed',
        import_record: @import_record,
        errors: @errors
      )
    end
  end
end
