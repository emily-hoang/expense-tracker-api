module Services
  class TransactionCategorizer
    # Default categorization rules based on merchant patterns
    DEFAULT_RULES = {
      'Groceries' => ['COLES', 'WOOLWORTHS', 'IGA', 'RITCHIES', 'SCULLI BROS'],
      'Coffee & Dining' => ['COFFEE', 'CAFE', 'RESTAURANT', 'GRAMS', 'BAKERY', 'DELIGHT'],
      'Fitness' => ['GYM', 'FITNESS', 'ANYTIME FITNESS', 'YMCA', 'WATERMARC'],
      'Entertainment' => ['HOTEL', 'BAR', 'CINEMA', 'LIQUORLAND', 'DAN MURPHY'],
      'Shopping' => ['KMART', 'TARGET', 'SHEIN'],
      'Transport' => ['MYKI', 'UBER', 'TAXI'],
      'Health' => ['PHARMACY', 'CHEMIST', 'HEALTH', 'DISCOUNT DRUG'],
      'Utilities' => ['COUNCIL', 'WATER', 'ELECTRICITY'],
      'Transfer' => ['TRANSFER', 'RECEIVED FROM']
    }.freeze
    
    def initialize(user)
      @user = user
      @user_mappings = load_user_mappings
    end
    
    def categorize(merchant_name, description)
      # First, check user's custom mappings
      category = check_user_mappings(description)
      return category if category
      
      # Then, check default rules
      category = check_default_rules(merchant_name)
      return category if category
      
      # Return uncategorized
      nil
    end
    
    def learn_from_expense(expense)
      return unless expense.category && expense.merchant_name
      
      # Create or update merchant mapping
      mapping = @user.merchant_mappings.find_or_initialize_by(
        merchant_pattern: Regexp.escape(expense.merchant_name)
      )
      
      mapping.assign_attributes(
        merchant_name: expense.merchant_name,
        category: expense.category
      )
      
      mapping.save
      mapping.increment_usage!
    end
    
    private
    
    def load_user_mappings
      MerchantMapping.for_user(@user).includes(:category).to_a
    end
    
    def check_user_mappings(description)
      mapping = @user_mappings.find { |m| m.matches?(description) }
      mapping&.category
    end
    
    def check_default_rules(merchant_name)
      return nil unless merchant_name
      
      merchant_upper = merchant_name.upcase
      
      DEFAULT_RULES.each do |category_name, patterns|
        if patterns.any? { |pattern| merchant_upper.include?(pattern) }
          return find_or_create_category(category_name)
        end
      end
      
      nil
    end
    
    def find_or_create_category(name)
      @user.categories.find_or_create_by(name: name) do |cat|
        cat.color = generate_color
        cat.is_system = true
      end
    end
    
    def generate_color
      # Generate random pastel color
      "##{SecureRandom.hex(3)}"
    end
  end
end
