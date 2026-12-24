require 'minitest/autorun'
require 'fileutils'

require_relative '../../../lib/dsl'

class RCMSymlinkTest < Minitest::Test
  DIR_PATH = './.dir_test.rcmtmp'.freeze

  Minitest.after_run do
    FileUtils.rm_r(DIR_PATH) if File.directory?(DIR_PATH)
  end

  # Clean up shared temp directory between tests to prevent order-dependent failures
  def setup
    FileUtils.rm_r(DIR_PATH) if File.directory?(DIR_PATH)
  end

  def test_create_symlink
    symlink_path = "#{DIR_PATH}/the_symlink"
    symlink_target = "#{DIR_PATH}/the_symlink_target"

    configure_from_scratch do
      symlink symlink_path do
        manage directory
        symlink_target
      end
    end

    assert File.symlink?(symlink_path)
    assert_equal symlink_target, File.readlink(symlink_path)
  end

  def test_change_symlink
    symlink_path = "#{DIR_PATH}/the_symlink"
    symlink_target1 = "#{DIR_PATH}/the_symlink_target1"
    symlink_target2 = "#{DIR_PATH}/the_symlink_target2"

    configure_from_scratch do
      symlink original do
        path symlink_path
        manage directory
        symlink_target1
      end

      symlink changed do
        path symlink_path
        requires symlink original
        symlink_target2
      end
    end

    assert File.symlink?(symlink_path)
    assert_equal symlink_target2, File.readlink(symlink_path)
  end

  # Applied twice, as the second run must find nothing left to remove or back up
  def test_absent_dangling_symlink
    symlink_path = create_link('unavailable')
    2.times { configure_from_scratch { symlink(symlink_path) { is absent } } }

    refute File.symlink?(symlink_path)
    assert_equal ['unavailable'], Dir["#{DIR_PATH}/.rcmbackup/*"].map { File.readlink(_1) }
  end

  # The first run removes the managed directory too, so the second finds neither
  def test_absent_dangling_symlink_with_managed_directory
    symlink_path = create_link('unavailable')
    2.times { remove_without_backup(symlink_path) }

    refute File.directory?(DIR_PATH)
  end

  # Neither moving a link to the backup nor deleting it may reach its target
  def test_absent_symlink_keeps_target
    FileUtils.mkdir_p("#{DIR_PATH}/target")
    File.write("#{DIR_PATH}/target/file", 'content')

    %w[target target/file].each do |target|
      symlink_path = create_link(target)
      configure_from_scratch { symlink(symlink_path) { is absent } }
      refute File.symlink?(symlink_path), "Link to #{target} left in place"

      remove_without_backup(create_link(target))
      refute File.symlink?(symlink_path), "Link to #{target} left in place without backup"
      assert_equal 'content', File.read("#{DIR_PATH}/target/file")
    end
  end

  private

  def create_link(target)
    FileUtils.mkdir_p(DIR_PATH)
    "#{DIR_PATH}/the_link".tap { File.symlink(target, _1) }
  end

  def remove_without_backup(symlink_path)
    configure_from_scratch do
      symlink symlink_path do
        is absent
        manage directory and without backup
      end
    end
  end
end
