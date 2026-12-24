require 'minitest/autorun'
require 'fileutils'

require_relative '../../../lib/dsl'

class RCMFileTest < Minitest::Test
  FILE_PATH = './.file_test.rcmtmp'.freeze
  DIR_PATH = './.dir_test.rcmtmp'.freeze

  Minitest.after_run do
    File.unlink(FILE_PATH) if File.file?(FILE_PATH)
    FileUtils.rm_r(DIR_PATH) if File.directory?(DIR_PATH)
  end

  # Clean up shared temp file between tests to prevent order-dependent failures
  def setup
    File.unlink(FILE_PATH) if File.file?(FILE_PATH)
    FileUtils.rm_r(DIR_PATH) if File.directory?(DIR_PATH)
  end

  def test_create_file_from_string
    text = 'Hello World!'
    configure_from_scratch do
      file FILE_PATH do
        text
      end
    end
    assert_equal text, File.read(FILE_PATH)
  end

  def test_create_file_from_array
    arr = %w[Hello World and Hello Universe]
    configure_from_scratch do
      file FILE_PATH do
        arr
      end
    end
    assert_equal arr.join("\n"), File.read(FILE_PATH)
  end

  def test_file_absent
    configure_from_scratch do
      file create do
        path FILE_PATH
        is present
        the text
      end

      file delete do
        path FILE_PATH
        is absent
      end
    end

    refute File.file?(FILE_PATH)
  end

  def test_file_absent_with_empty_directory
    file_path = "#{DIR_PATH}/test_file_absent_with_empty_directory/bar/baz/foo.txt"

    configure_from_scratch do
      file create empty directory do
        path file_path
        manage directory
        the text
      end

      file delete empty directory do
        path file_path
        is absent
        manage directory and without backup
        requires file create empty directory
      end
    end

    refute File.file?(file_path)
    refute File.directory?(File.dirname(file_path))
    refute File.directory?(File.dirname(File.dirname(file_path)))
  end

  # Never created, so there is neither a file nor a parent directory to remove
  def test_file_absent_with_missing_directory
    file_path = "#{DIR_PATH}/missing/foo.txt"
    configure_from_scratch do
      file file_path do
        is absent
        manage directory
      end
    end

    refute File.directory?(DIR_PATH)
  end

  # The first run removes the empty parent directories too, so the second finds none
  def test_file_absent_repeated_with_empty_directory
    file_path = "#{DIR_PATH}/foo/bar.txt"
    FileUtils.mkdir_p(File.dirname(file_path))
    File.write(file_path, 'content')
    2.times { remove_without_backup(file_path) }

    refute File.directory?(DIR_PATH)
  end

  def test_file_absent_keeps_current_directory
    assert_keeps_current_directory('foo.txt')
  end

  def test_file_absent_keeps_current_directory_above_empty_one
    assert_keeps_current_directory('sub/foo.txt')
  end

  def test_file_absent_keeps_current_directory_given_by_absolute_path
    assert_keeps_current_directory(File.expand_path("#{DIR_PATH}/foo.txt"))
  end

  def test_create_file_from_sourcefile
    text = 'Hello World!'
    source_path = "#{FILE_PATH}.source.rcmtmp"
    File.write(source_path, text)

    configure_from_scratch do
      file FILE_PATH do
        from sourcefile
        source_path
      end
    end
    assert_equal File.read(source_path), File.read(FILE_PATH)
  ensure
    File.unlink(source_path) if File.file?(source_path)
  end

  def test_create_file_from_template
    configure_from_scratch do
      file FILE_PATH do
        from template
        'One plus two is <%= 1 + 2 %>!'
      end
    end
    assert_equal 'One plus two is 3!', File.read(FILE_PATH)
  end

  def test_line
    File.write(FILE_PATH, "Hey there\n")
    configure_from_scratch { file(FILE_PATH) { line 'Whats up?' } }
    assert_equal "Hey there\nWhats up?\n", File.read(FILE_PATH)
  end

  def test_line_absent
    File.write(FILE_PATH, "Hey there\nWhats up?")
    configure_from_scratch do
      file FILE_PATH do
        line 'Whats up?'
        is absent
      end
    end
    assert_equal 'Hey there', File.read(FILE_PATH)

    File.write(FILE_PATH, "Hey there\nWhats up?")
    configure_from_scratch do
      file FILE_PATH do
        line 'Hey there'
        is absent
      end
    end
    assert_equal 'Whats up?', File.read(FILE_PATH)
  end

  # Applied twice, as the second run must find both lines and not add them again
  def test_line_declarations_repeated
    2.times do
      apply_line('one')
      assert_equal "one\ntwo\n", apply_line('two')
    end
  end

  def test_line_removed_then_appended
    File.write(FILE_PATH, "one\ntwo\n")
    assert_equal "one\n", apply_line('two', :absent)
    assert_equal "one\nthree\n", apply_line('three')
  end

  def test_line_appended_on_its_own_line
    { 'one' => "one\ntwo\n", '' => "two\n", "one\ntwo" => "one\ntwo" }.each do |before, after|
      File.write(FILE_PATH, before)
      assert_equal after, apply_line('two')
    end
  end

  def test_line_absent_keeps_other_lines
    { "two\n" => '', "one\r\ntwo\r\n" => "one\r\n", "one\n" => "one\n" }.each do |before, after|
      File.write(FILE_PATH, before)
      assert_equal after, apply_line('two', :absent)
    end
  end

  def test_line_declared_with_newline_is_not_doubled
    assert_equal "one\n", apply_line("one\n")
  end

  def test_manage_directory
    file_path = "#{DIR_PATH}/foo/bar/baz/foo.txt"
    configure_from_scratch do
      file file_path do
        manage directory
        :content
      end
    end
    assert File.directory?(File.dirname(file_path))
    assert File.exist?(file_path)
    assert_equal :content, File.read(file_path).to_sym
  end

  def test_backup
    file_path = "#{DIR_PATH}/foo/backup-me.txt"
    original_content = 'original_content'
    backup_path = "#{DIR_PATH}/foo/.rcmbackup/backup-me.txt.d4c3af73588ce06c32ed04d1b79801286109ea265712a2bd3fdc3ed01c82bb86"

    configure_from_scratch do
      file original do
        path file_path
        manage directory
        original_content
      end

      file new do
        path file_path
        manage directory
        requires file original
        :new_content
      end
    end

    assert File.file?(backup_path)
    assert_equal original_content, File.read(backup_path)
    assert File.file?(file_path)
    assert_equal :new_content.to_s, File.read(file_path)
  end

  private

  # Without backup, as a backup directory would keep the parent from being empty
  def remove_without_backup(file_path)
    configure_from_scratch do
      file file_path do
        is absent
        manage directory and without backup
      end
    end
  end

  # Removes the only file below the current directory, which itself must stay.
  # Applied twice, as the second run starts with the directory already empty.
  def assert_keeps_current_directory(file_path)
    FileUtils.mkdir_p(DIR_PATH)
    Dir.chdir(DIR_PATH) do
      FileUtils.mkdir_p(File.dirname(file_path))
      File.write(file_path, 'content')
      2.times { remove_without_backup(file_path) }
    end

    assert File.directory?(DIR_PATH), "Current directory removed with #{file_path}"
    assert_empty Dir.children(DIR_PATH)
  end

  # Applies one line resource in a run of its own and returns the file's content
  def apply_line(text, state = :present)
    configure_from_scratch do
      file FILE_PATH do
        line text
        is state
      end
    end
    File.read(FILE_PATH)
  end
end
