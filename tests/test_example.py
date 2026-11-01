import unittest

class TestExample(unittest.TestCase):
    def test_new_function_exists(self):
        # Import the module to check if new_function exists
        import scripts.example as example_module
        
        # Check that the function exists
        self.assertTrue(hasattr(example_module, 'new_function'))
        
    def test_new_function_output(self):
        # Import the module
        import scripts.example as example_module
        
        # Capture output of new_function (optional test)
        import io
        import sys
        
        # Redirect stdout to capture output
        captured_output = io.StringIO()
        sys.stdout = captured_output
        
        # Call the function
        example_module.new_function()
        
        # Reset stdout
        sys.stdout = sys.__stdout__
        
        # Check that output was captured (if needed)
        self.assertEqual(captured_output.getvalue().strip(), "Hello, World!")

if __name__ == '__main__':
    unittest.main()