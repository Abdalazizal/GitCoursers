import unittest
from check_dart_delimiters import check, LexicalError

class DelimiterRegression(unittest.TestCase):
    def test_nested_interpolation(self):
        check("final x = '${a['key'] == true ? 'yes' : 'no'}';")
    def test_comments_and_raw_strings(self):
        check("/* /* [ */ ] */ final x = r'[{}'; // )\n")
    def test_triple_quoted(self):
        check("final x = '''text\n${a['k']}\n''';")
    def test_extra_close(self):
        with self.assertRaises(LexicalError):check('Wrap(children:[Text(x))]);')
    def test_unterminated_string(self):
        with self.assertRaises(LexicalError):check("final x = '${a['k']}\n';")
    def test_unclosed_interpolation(self):
        with self.assertRaises(LexicalError):check("final x = '${foo(")
    def test_extra_brace(self):
        with self.assertRaises(LexicalError):check('class A {} }')
    def test_missing_close(self):
        with self.assertRaises(LexicalError):check('Widget x()=>Stack(children:[Align(child:Text(x)]);')

if __name__ == '__main__':unittest.main()
