;;; file-chooser.el --- Use Dired as the XDG file picker -*-
;; -*- lexical-binding: t; -*-
(require 'dired)

(defvar my/chooser-request nil "Plist describing the pending request, or nil.")

(defvar my/chooser--dying nil "Frame currently being deleted.")

(defvar my/chooser-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "C-c C-c") #'my/chooser-accept)
    (define-key map (kbd "C-c C-k") #'my/chooser-cancel)
    map))

(define-minor-mode my/chooser-mode
  "Active while an application is waiting for a file."
  :global t :lighter " CHOOSE[C-c C-c / C-c C-k]")

(defun my/chooser-open (multiple directory save path out lock)
  "Start a request.  Called by the wrapper script through emacsclient."
  (when my/chooser-request (my/chooser-cancel))
  (setq my/chooser-request
        (list :multiple multiple :directory directory :save save
              :path path :out out :lock lock
              :frame (make-frame '((name . "File chooser")))))
  (my/chooser-mode 1)
  (let ((dir (cond ((file-directory-p path) path)
                   ((file-name-directory path))
                   (t "~/"))))
    (select-frame-set-input-focus (plist-get my/chooser-request :frame))
    (delete-other-windows)
    (switch-to-buffer (dired-noselect (file-name-as-directory dir))))
  (message (cond (save "Go to the target directory, then C-c C-c")
                 (directory "Go into (or mark) a directory, then C-c C-c")
                 (t "Put point on a file (or mark files), then C-c C-c")))
  nil)

(defun my/chooser--finish (files)
  "Report FILES to the waiting wrapper and close the chooser frame."
  (when-let* ((req my/chooser-request))
    ;; Clear first, so deleting the frame below does not cancel again.
    (setq my/chooser-request nil)
    (my/chooser-mode -1)
    (unwind-protect
        (when files
          (let ((coding-system-for-write 'utf-8-unix))
            (write-region (concat (mapconcat #'expand-file-name files "\n") "\n")
                          nil (plist-get req :out))))
      (delete-file (plist-get req :lock))
      (let ((frame (plist-get req :frame)))
        (when (and (frame-live-p frame) (not (eq frame my/chooser--dying)))
          (ignore-errors (delete-frame frame)))))))

(defun my/chooser--frame-deleted (frame)
  "Cancel the pending request if FRAME is the chooser frame."
  (when (and my/chooser-request
             (eq frame (plist-get my/chooser-request :frame)))
    (let ((my/chooser--dying frame))
      (my/chooser--finish nil))))

(add-hook 'delete-frame-functions #'my/chooser--frame-deleted)

(defun my/chooser-accept ()
  "Send the selection to the application.
When opening a file from a file-visiting buffer, send that file."
  (interactive)
  (let* ((req my/chooser-request)
         (save (plist-get req :save))
         (directory (plist-get req :directory)))
    (cond
     ((and buffer-file-name (not save) (not directory))
      (unless (or (file-exists-p buffer-file-name) (buffer-modified-p))
        (user-error "This buffer's file does not exist yet"))
      (when (and (buffer-modified-p)
                 (y-or-n-p "Save buffer before sending? "))
        (save-buffer))
      (unless (file-exists-p buffer-file-name)
        (user-error "This buffer's file does not exist yet"))
      (my/chooser--finish (list buffer-file-name)))
     ((not (derived-mode-p 'dired-mode))
      (user-error (if (or save directory)
                      "Switch to a Dired buffer first"
                    "Switch to a Dired or file buffer first")))
     (save
      (my/chooser--finish
       (list (read-file-name
              "Save as: " (dired-current-directory) nil nil
              (file-name-nondirectory (plist-get req :path))))))
     (directory
      (my/chooser--finish
       (list (directory-file-name
              (or (and (save-excursion
                         (goto-char (point-min))
                         (re-search-forward (dired-marker-regexp) nil t))
                       (car (dired-get-marked-files nil nil #'file-directory-p)))
                  (dired-current-directory))))))
     (t
      (let ((files (dired-get-marked-files)))
        (when (seq-some #'file-directory-p files)
          (user-error "Select files, not directories"))
        (when (and (cdr files) (not (plist-get req :multiple)))
          (user-error "Only one file allowed"))
        (my/chooser--finish files))))))

(defun my/chooser-cancel ()
  "Abort the request."
  (interactive)
  (my/chooser--finish nil))

(provide 'file-chooser)
