class PyMobileDevice3Exception(Exception): pass
class PasswordRequiredError(PyMobileDevice3Exception): pass
class PasscodeRequiredError(PyMobileDevice3Exception): pass
class PairingDialogResponsePendingError(PyMobileDevice3Exception): pass
class UserDeniedPairingError(PyMobileDevice3Exception): pass
class ConnectionTerminatedError(PyMobileDevice3Exception): pass
class AfcException(PyMobileDevice3Exception, OSError): pass
class AfcFileNotFoundError(AfcException): pass
