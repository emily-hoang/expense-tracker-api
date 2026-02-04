require 'csv'

module Services
  class CsvParserService
    REQUIRED_HEADERS = ['Entered Date', 'Transaction Description', 'Amount'].freeze
    
    def initialize(file_path)
      @file_path = file_path
      @errors = []
    end
    
    def parse
      validate_file!
      
      rows = []
      CSV.foreach(@file_path, headers: true, encoding: 'bom|utf-8') do |row|
        next if skip_row?(row)
        
        parsed_row = parse_row(row)
        rows << parsed_row if parsed_row
      end
      
      {
        success: @errors.empty?,
        rows: rows,
        errors: @errors,
        total_count: rows.size
      }
    rescue CSV::MalformedCSVError => e
      {
        success: false,
        rows: [],
        errors: ["Invalid CSV format: #{e.message}"],
        total_count: 0
      }
    end
    
    private
    
    def validate_file!
      unless File.exist?(@file_path)
        @errors << "File not found"
        return
      end
      
      # Check headers
      headers = CSV.read(@file_path, headers: true, encoding: 'bom|utf-8').headers
      missing = REQUIRED_HEADERS - headers
      
      if missing.any?
        @errors << "Missing required columns: #{missing.join(', ')}"
      end
    end
    
    def skip_row?(row)
      # Skip system messages and empty rows
      description = row['Transaction Description'].to_s
      
      return true if description.empty?
      return true if description.match?(/Insufficient funds/)
      return true if row['Amount'].to_s.strip == '$0.00'
      
      false
    end
    
    def parse_row(row)
      {
        date: parse_date(row),
        description: row['Transaction Description'],
        merchant: extract_merchant(row['Transaction Description']),
        amount: parse_amount(row['Amount']),
        transaction_type: determine_type(row['Amount']),
        balance: parse_amount(row['Balance']),
        raw_data: row.to_h
      }
    rescue StandardError => e
      @errors << "Error parsing row: #{e.message}"
      nil
    end
    
    def parse_date(row)
      # Use Effective Date if available, otherwise Entered Date
      date_string = row['Effective Date'].presence || row['Entered Date']
      
      # Handle DD/MM/YYYY format
      Date.strptime(date_string, '%d/%m/%Y')
    rescue ArgumentError
      # Try other formats
      Date.parse(date_string)
    rescue StandardError => e
      @errors << "Invalid date: #{date_string}"
      Date.today
    end
    
    def parse_amount(amount_string)
      return 0.0 unless amount_string
      
      # Remove currency symbols and commas, handle negatives
      cleaned = amount_string.gsub(/[\$,]/, '').strip
      
      # Handle formats like "-$3.00" or "$3.00-"
      is_negative = cleaned.include?('-')
      value = cleaned.gsub('-', '').to_f
      
      is_negative ? -value : value
    end
    
    def extract_merchant(description)
      Services::MerchantExtractor.new(description).extract
    end
    
    def determine_type(amount_string)
      amount = parse_amount(amount_string)
      
      if amount > 0
        'income'
      elsif amount < 0
        'expense'
      else
        'neutral'
      end
    end
  end
end
