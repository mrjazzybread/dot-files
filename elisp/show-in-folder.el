;; -*- lexical-binding: t; -*-

(require 'dbus)
(require 'dired-x)
(require 'url-parse)
(require 'url-util)

(defconst my/fm-service "org.freedesktop.FileManager1")
(defconst my/fm-path "/org/freedesktop/FileManager1")

(defun my/fm-uri-to-file (uri)
  "Convert a file:// URI to a file name."
  (decode-coding-string
   (url-unhex-string (url-filename (url-generic-parse-url uri)))
   'utf-8))

(defun my/fm-show-items (uris _startup-id)
  "Open the parent directory of each of URIS, with point on the item."
  (dolist (uri uris)
    ;; Run later, so the caller gets its reply immediately.
    (run-at-time 0 nil #'dired-other-frame (my/fm-uri-to-file uri)))
  :ignore)

(defun my/fm-show-folders (uris _startup-id)
  "Open each of URIS in Dired."
  (dolist (uri uris)
    (run-at-time 0 nil #'dired-other-frame
                 (file-name-as-directory (my/fm-uri-to-file uri))))
  :ignore)

(dbus-register-service :session my/fm-service :replace-existing)
(dbus-register-method :session my/fm-service my/fm-path my/fm-service
                      "ShowItems" #'my/fm-show-items)
(dbus-register-method :session my/fm-service my/fm-path my/fm-service
                      "ShowFolders" #'my/fm-show-folders)

(provide 'show-in-folder)
