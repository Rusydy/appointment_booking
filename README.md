# Appointment Booking System - Alodokter Technical Assignment

## Tech Stack
- **Framework**: Ruby on Rails 8.1.2 (API mode)
- **Database**: SQLite3 (development/test)
- **Testing**: Minitest with Factory Bot, Shoulda Matchers, and Mocha
- **Ruby Version**: 3.4.7

## Setup Instructions

### Prerequisites
```bash
# Check Ruby version
ruby --version  # Should be 3.4.7

# Check Rails version
rails --version  # Should be 8.1.2
```

### Installation
```bash
# Clone repository
git clone <repository-url>
cd appointment_booking

# Install dependencies
bundle install

# Setup database
rails db:create
rails db:migrate

# Run tests
rails test

# Start server
rails server
```

### Health Check
```bash
# Development
curl http://localhost:3000/health

# Expected: {"status":"ok","timestamp":"...","database":{...},"environment":"development",...}
```

## Project Structure
```
appointment_booking/
├── app/
│   ├── controllers/
│   │   ├── application_controller.rb
│   │   └── health_controller.rb
│   ├── models/
│   └── services/
├── config/
│   ├── database.yml
│   └── routes.rb
├── db/
│   └── schema.rb
├── test/
│   ├── controllers/
│   │   └── health_controller_test.rb
│   ├── factories/
│   ├── models/
│   └── test_helper.rb
└── storage/
    ├── development.sqlite3
    └── test.sqlite3
```

## Development Approach
This project follows **Test-Driven Development (TDD)**:
1. 🔴 **Red**: Write failing test
2. 🟢 **Green**: Write minimal code to pass
3. 🔵 **Refactor**: Improve code quality

## Steps
- [x] Phase 1: Health Check
- [ ] Phase 2: Appointment Model with validations
- [ ] Phase 3: Concurrency handling
- [ ] Phase 4: API endpoints
- [ ] Phase 5: Frontend integration
- [ ] Phase 6: Production readiness

## Running Tests
```bash
# All tests
rails test

# Specific test file
rails test test/controllers/health_controller_test.rb

# With coverage
COVERAGE=true rails test
```

## Author
Rusydy - Alodokter Technical Assignment
